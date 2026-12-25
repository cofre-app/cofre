"""End-to-end test of the browser extension, with the real Cofre, connector and browser.

  python tools/e2e/run.py chrome|edge WORKDIR [--app FOLDER_WITH_COFRE_EXE] [--ext FOLDER]

WORKDIR needs e2e.kdbx (make_vault.dart), cert.pem and key.pem. Uses a new
browser profile and made-up sites on this computer. Cofre's settings file is
put back afterwards. --ext tests another copy of the extension, such as the
one packed for the store. Windows only; Python standard library only.
"""
import base64, ctypes, http.server, json, msvcrt, os, shutil, ssl, subprocess, sys, threading, time, winreg
from ctypes import wintypes as w

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
which, WORK = sys.argv[1], os.path.abspath(sys.argv[2])
APP = os.path.abspath(sys.argv[sys.argv.index('--app') + 1]) if '--app' in sys.argv else \
    os.path.join(ROOT, r'build\windows\x64\runner\Release')
BROWSER = {'chrome': r'C:\Program Files\Google\Chrome\Application\chrome.exe',
           'edge': r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'}[which]
VENDOR = {'chrome': r'Google\Chrome', 'edge': r'Microsoft\Edge'}[which]
EXT = os.path.abspath(sys.argv[sys.argv.index('--ext') + 1]) if '--ext' in sys.argv else os.path.join(ROOT, 'extension')
EXT_ID = open(os.path.join(ROOT, 'extension', 'ID.txt')).read().strip()
HOST = 'dev.cofre.bridge'
PORT = 8443
passed, failed = [], []


def check(name, ok, detail=''):
    (passed if ok else failed).append(name)
    print(('PASS ' if ok else 'FAIL ') + name + ('' if ok else f'   <- {detail}'), flush=True)


# ---- Made-up websites ----
FORM = '<form onsubmit="return false">{}</form>'
PAGES = {
    'shop.example': '<input name=q type=search><form id=news><input type=email name=newsletter></form>' +
        FORM.format('<input name=user><input type=password name=pass><button>Go</button>') +
        '<script>window.log=[];addEventListener("input",e=>log.push(e.target.name))</script>',
    'step.example': FORM.format('<label>Email <input type=email name=user autocomplete="username webauthn"></label>'),
    'mail.example': FORM.format('<input type=email name=user><input type=password name=pass>'),
    'plain.example': FORM.format('<input name=user><input type=password name=pass>'),
    'shop.example.evil.example': FORM.format('<input name=user><input type=password name=pass>'),
    'frame.shop.example': f'<iframe src="https://evil.example:{PORT}/"></iframe>',
    'evil.example': FORM.format('<input name=user><input type=password name=pass>'),
    'shadow.shop.example': '<x-l></x-l><script>customElements.define("x-l",class extends HTMLElement{connectedCallback(){'
        'this.attachShadow({mode:"open"}).innerHTML="<form><input name=user><input type=password name=pass></form>"}})</script>',
    'signup.shop.example': FORM.format('<input name=user><input type=password name=old autocomplete=current-password>'
        '<input type=password name=pass autocomplete=new-password>'),
    'new.example': FORM.format('<input name=first placeholder="First name"><input type=email name=mail>'
        '<input type=password name=pass autocomplete=new-password><input type=password name=again autocomplete=new-password>'),
    'steps.example': FORM.format('<input name=kept autocomplete=username value="kept@x.example" style="display:none">'
        '<input type=password name=pass>'),
    'change.shop.example': FORM.format('<input type=password name=a><input type=password name=b><input type=password name=c>'),
    'empty.shop.example': '<p>No form here</p>',
}


class Site(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        body = ('<!doctype html><meta charset=utf-8><title>t</title>' +
                PAGES.get(self.headers['Host'].split(':')[0], 'none')).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'text/html')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


def serve(port, tls):
    s = http.server.ThreadingHTTPServer(('127.0.0.1', port), Site)
    if tls:
        c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        c.load_cert_chain(os.path.join(WORK, 'cert.pem'), os.path.join(WORK, 'key.pem'))
        s.socket = c.wrap_socket(s.socket, server_side=True)
    threading.Thread(target=s.serve_forever, daemon=True).start()


# ---- The browser, over its debugging pipe ----
class Browser:
    def __init__(self):
        r1, w1 = os.pipe()
        r2, w2 = os.pipe()
        handles = [msvcrt.get_osfhandle(r1), msvcrt.get_osfhandle(w2)]
        for h in handles:
            os.set_handle_inheritable(h, True)
        si = subprocess.STARTUPINFO(lpAttributeList={'handle_list': handles})
        self.profile = os.path.join(WORK, 'profile-' + which)
        shutil.rmtree(self.profile, ignore_errors=True)
        self.process = subprocess.Popen([
            BROWSER, f'--user-data-dir={self.profile}', '--remote-debugging-pipe',
            f'--remote-debugging-io-pipes={handles[0]},{handles[1]}', '--enable-unsafe-extension-debugging',
            '--edge-skip-compat-layer-relaunch', '--disable-sync',
            '--disable-features=msImplicitSignin,msEdgeFRE', '--no-first-run', '--no-default-browser-check', '--ignore-certificate-errors', '--lang=en-US',
            '--host-resolver-rules=MAP *.example 127.0.0.1', '--window-size=900,700', 'about:blank',
        ], startupinfo=si, close_fds=True)
        os.close(r1)
        os.close(w2)
        self.out, self.inp = w1, r2
        self.n, self.replies, self.cv = 0, {}, threading.Condition()
        threading.Thread(target=self._read, daemon=True).start()

    def _read(self):
        buf = b''
        while True:
            try:
                d = os.read(self.inp, 65536)
            except OSError:
                return
            if not d:
                return
            buf += d
            while b'\0' in buf:
                m, buf = buf.split(b'\0', 1)
                m = json.loads(m)
                if 'id' in m:
                    with self.cv:
                        self.replies[m['id']] = m
                        self.cv.notify_all()

    def call(self, method, session=None, **params):
        self.n += 1
        n = self.n
        m = {'id': n, 'method': method, 'params': params}
        if session:
            m['sessionId'] = session
        os.write(self.out, json.dumps(m).encode() + b'\0')
        with self.cv:
            if not self.cv.wait_for(lambda: n in self.replies, 30):
                raise TimeoutError(method)
            r = self.replies.pop(n)
        if 'error' in r:
            raise RuntimeError(f"{method}: {r['error']}")
        return r['result']

    def targets(self):
        return self.call('Target.getTargets', filter=[{}])['targetInfos']

    def attach(self, target):
        return self.call('Target.attachToTarget', targetId=target, flatten=True)['sessionId']

    def js(self, session, code):
        r = self.call('Runtime.evaluate', session, expression=code, returnByValue=True, awaitPromise=True)
        if 'exceptionDetails' in r:
            raise RuntimeError(r['exceptionDetails'])
        return r['result'].get('value')

    def open(self, url):
        target = self.call('Target.createTarget', url=url)['targetId']
        s = self.attach(target)
        for _ in range(50):
            if self.js(s, 'document.readyState') == 'complete' and self.js(s, 'location.href') != 'about:blank':
                break
            time.sleep(.1)
        self.call('Target.activateTarget', targetId=target)
        return target, s

    def click_extension(self, target, wait=3.0):
        """Clicks the toolbar button; returns the popup's session and final text."""
        popup_url = f'chrome-extension://{EXT_ID}/popup.html'
        self.close_popup()
        self.call('Extensions.triggerAction', id=EXT_ID, targetId=self.tab_of(target))
        text, session, end = '', None, time.time() + wait + 5
        stable = 0
        while time.time() < end:
            p = [t for t in self.targets() if t['url'] == popup_url and t['type'] == 'page']
            if not p:
                if text:
                    break  # it closed itself
                time.sleep(.05)
                continue
            try:
                session = session or self.attach(p[0]['targetId'])
                now = self.js(session, "document.getElementById('main')?.innerText || ''")
            except (RuntimeError, TimeoutError):
                session = None  # still loading, or just closed
                time.sleep(.05)
                continue
            stable = stable + 1 if now == text and now and 'Asking' not in now else 0
            text = now or text
            if stable > 8:
                break
            time.sleep(.05)
        return session, text

    def tab_of(self, page):
        # Pages are driven by id, but the toolbar button belongs to the 'tab'
        # around them; each test page has its own address, so match on that.
        info = next(t for t in self.targets() if t['targetId'] == page)
        return next(t['targetId'] for t in self.targets() if t['type'] == 'tab' and t['url'] == info['url'])

    def close_popup(self):
        for t in self.targets():
            if t['url'].startswith(f'chrome-extension://{EXT_ID}/popup'):
                self.call('Target.closeTarget', targetId=t['targetId'])
        time.sleep(.3)


# ---- Cofre, by messages to its window (doesn't move the mouse) ----
ctypes.windll.shcore.SetProcessDpiAwareness(2)
user32 = ctypes.windll.user32
user32.FindWindowW.restype = user32.FindWindowExW.restype = w.HWND
user32.FindWindowExW.argtypes = [w.HWND, w.HWND, w.LPCWSTR, w.LPCWSTR]
user32.PostMessageW.argtypes = [w.HWND, w.UINT, w.WPARAM, w.LPARAM]


class Cofre:
    def __init__(self):
        self.process = subprocess.Popen([os.path.join(APP, 'Cofre.exe')])
        for _ in range(100):
            self.window = user32.FindWindowW('FLUTTER_RUNNER_WIN32_WINDOW', 'Cofre')
            if self.window:
                break
            time.sleep(.1)
        time.sleep(3)
        self.view = user32.FindWindowExW(self.window, None, None, None)

    def type(self, text):
        for c in text:
            user32.PostMessageW(self.view, 0x102, ord(c), 1)
            time.sleep(.03)

    def key(self, code):
        user32.PostMessageW(self.view, 0x100, code, 1)
        user32.PostMessageW(self.view, 0x101, code, 0xC0000001)
        time.sleep(.3)

    def unlock(self):
        width, height = self.size()
        self.click(width // 2, int(height * .562))  # the password box
        time.sleep(.5)
        self.type('e2e')
        time.sleep(.5)
        self.key(13)
        time.sleep(2.5)

    def click(self, x, y):
        at = (y << 16) | x
        for m, k in ((0x200, 0), (0x201, 1), (0x202, 0)):
            user32.PostMessageW(self.view, m, k, at)
            time.sleep(.1)

    def size(self):
        r = w.RECT()
        user32.GetClientRect(self.view, ctypes.byref(r))
        return r.right, r.bottom

    def picture(self, name):
        path = os.path.join(WORK, name)
        subprocess.run(['powershell', '-NoProfile', '-Command', f'''
Add-Type -AssemblyName System.Drawing
Add-Type 'using System;using System.Runtime.InteropServices;public class P{{[DllImport("user32.dll")]public static extern bool PrintWindow(IntPtr h,IntPtr d,uint f);}}'
$b=New-Object Drawing.Bitmap {self.size()[0]},{self.size()[1]};$g=[Drawing.Graphics]::FromImage($b);$d=$g.GetHdc()
[void][P]::PrintWindow([IntPtr]{self.view},$d,3);$g.ReleaseHdc($d);$b.Save('{path}')'''], check=True)

    def close(self):
        user32.PostMessageW(self.window, 0x10, 0, 0)
        try:
            self.process.wait(20)
        except subprocess.TimeoutExpired:
            self.process.kill()


# ---- The test ----
def fields(b, s, root='document'):
    return b.js(s, f"Object.fromEntries([...{root}.querySelectorAll('input')].map(e=>[e.name,e.value]))")


def main():
    global EXT_ID
    prefs = os.path.join(os.environ['APPDATA'], r'Cofre\Cofre\shared_preferences.json')
    before = open(prefs, 'rb').read() if os.path.exists(prefs) else None
    key = rf'Software\{VENDOR}\NativeMessagingHosts\{HOST}'
    try:
        old_host = winreg.QueryValue(winreg.HKEY_CURRENT_USER, key)
    except OSError:
        old_host = None
    if user32.FindWindowW('FLUTTER_RUNNER_WIN32_WINDOW', 'Cofre'):
        sys.exit('Cofre is open. Close it first.')
    cofre = b = None
    url = lambda host: f'https://{host}:{PORT}/'
    try:
        os.makedirs(os.path.dirname(prefs), exist_ok=True)
        shutil.copy(os.path.join(WORK, 'e2e.kdbx'), os.path.join(WORK, 'running.kdbx'))  # this test saves to it
        with open(prefs, 'w') as f:
            json.dump({'flutter.lastVaultPath': os.path.join(WORK, 'running.kdbx'), 'flutter.language': 'en'}, f)
        winreg.SetValue(winreg.HKEY_CURRENT_USER, key, winreg.REG_SZ, os.path.join(APP, HOST + '.json'))
        serve(PORT, True)
        serve(8080, False)
        b = Browser()
        print(b.call('Browser.getVersion')['product'])
        loaded = b.call('Extensions.loadUnpacked', path=EXT)['id']
        if '--ext' in sys.argv:  # it has another id, so let that one in
            EXT_ID = loaded
            with open(os.path.join(APP, HOST + '.json')) as f:
                host = json.load(f)
            host.update(path=os.path.join(APP, host['path']), allowed_origins=[f'chrome-extension://{loaded}/'])
            with open(os.path.join(WORK, HOST + '.json'), 'w') as f:
                json.dump(host, f)
            winreg.SetValue(winreg.HKEY_CURRENT_USER, key, winreg.REG_SZ, os.path.join(WORK, HOST + '.json'))
        else:
            check('extension loads with its fixed id', loaded == EXT_ID)

        time.sleep(5)  # Edge's own start-up dialogs take the focus; get them over with
        for t in b.targets():
            if t['url'].startswith('edge://sync-confirmation'):
                b.call('Target.closeTarget', targetId=t['targetId'])

        shop, s = b.open(url('shop.example'))
        _, text = b.click_extension(shop)
        check('Cofre closed: says so', "isn't open" in text, text)

        cofre = Cofre()
        _, text = b.click_extension(shop)
        check('Cofre locked: says so', 'Unlock it' in text, text)
        cofre.unlock()
        cofre.picture(f'unlocked-{which}.png')
        _, text = b.click_extension(shop)
        check('first use: asks for permission', 'Click Allow there' in text, text)
        check('nothing filled before permission', fields(b, s)['pass'] == '', fields(b, s))
        time.sleep(1)
        cofre.picture(f'allow-{which}.png')
        width, height = cofre.size()
        scale = user32.GetDpiForWindow(w.HWND(cofre.window)) / 96
        cofre.click(int(width / 2 + 167 * scale), int(height / 2 + 107 * scale))  # Allow
        time.sleep(1)

        _, text = b.click_extension(shop)
        f = fields(b, s)
        check('fills user name and password', f['user'] == 'ana' and f['pass'] == 'shop-ñ"<pw>', (text, f))
        check('leaves search and newsletter boxes alone', f['q'] == '' and f['newsletter'] == '', f)
        check('the page notices the change', b.js(s, 'log.join()') == 'user,pass', b.js(s, 'log.join()'))

        step, s = b.open(url('step.example'))
        _, text = b.click_extension(step)
        check('two-step login: fills the user name', fields(b, s)['user'] == 'ana@mail.example' and 'next step' in text, text)

        mail, s = b.open(url('mail.example'))
        popup, text = b.click_extension(mail)
        check('several entries: offers a choice', 'Mail work' in text and 'Mail <b>home</b>' in text, text)
        picture(b, popup, 'popup')
        b.js(popup, "[...document.querySelectorAll('li button')].find(x=>x.innerText.includes('work')).click()")
        time.sleep(1.5)
        check('fills the chosen one', fields(b, s) == {'user': 'work', 'pass': 'work-pw'}, fields(b, s))

        for host, name in (('shop.example.evil.example', 'look-alike site'), ('evil.example', 'unknown site')):
            t, s = b.open(url(host))
            _, text = b.click_extension(t)
            check(f'{name}: nothing offered', 'No entry in Cofre' in text and fields(b, s)['pass'] == '', text)

        t, s = b.open(url('frame.shop.example'))
        _, text = b.click_extension(t)
        check("another site's form inside the page is not filled", 'no login box' in text, text)

        t, s = b.open(url('shadow.shop.example'))
        b.click_extension(t)
        f = fields(b, s, "document.querySelector('x-l').shadowRoot")
        check('fills forms inside web components', f['pass'] == 'shop-ñ"<pw>', f)

        t, s = b.open(url('signup.shop.example'))
        b.click_extension(t)
        f = fields(b, s)
        check('change-password page: only the current password', f['old'] == 'shop-ñ"<pw>' and f['pass'] == '', f)

        t, s = b.open(url('empty.shop.example'))
        _, text = b.click_extension(t)
        check('page without a form: says so', 'no login box' in text, text)

        t, s = b.open('http://shop.example:8080/')
        _, text = b.click_extension(t)
        check('unencrypted copy of a site: nothing offered', "isn't encrypted" in text and 'No entry' in text, text)
        t, s = b.open('http://plain.example:8080/')
        popup, text = b.click_extension(t)
        check('entry saved as http: warns first', 'could read' in text and fields(b, s)['pass'] == '', text)

        saving(b, cofre, url)

        # Another program of the same user, without the connector, gets nothing.
        check('only the connector may use the channel', direct_pipe() in ('', None), direct_pipe())

        cofre.close()
        code = cofre.process.returncode
        check('Cofre closes cleanly afterwards', code == 0, code)
        popup, text = b.click_extension(shop)
        b.js(popup, "document.querySelector('button.primary').click()")
        time.sleep(4)
        opened = user32.FindWindowW('FLUTTER_RUNNER_WIN32_WINDOW', 'Cofre')
        check('"Open Cofre" starts it', bool(opened), text)
        if opened:
            b.call('Browser.close')
            b = None
            time.sleep(2)
            check('and it stays open when the browser closes', bool(user32.IsWindow(w.HWND(opened))))
            user32.PostMessageW(opened, 0x10, 0, 0)
            time.sleep(3)
    finally:
        if b:
            try:
                b.call('Browser.close')
            except Exception:
                b.process.kill()
        if cofre and cofre.process.poll() is None:
            cofre.close()
        if before is None:
            os.path.exists(prefs) and os.remove(prefs)
        else:
            open(prefs, 'wb').write(before)
        if old_host is None:
            try:
                winreg.DeleteKey(winreg.HKEY_CURRENT_USER, key)
            except OSError:
                pass
        else:
            winreg.SetValue(winreg.HKEY_CURRENT_USER, key, winreg.REG_SZ, old_host)
    print(f'\n{len(passed)} passed, {len(failed)} failed')
    sys.exit(1 if failed else 0)


def saving(b, cofre, url):
    """Typing a login on a page and saving it from the popup."""
    def put(s, **values):
        for name, value in values.items():
            b.js(s, f"document.querySelector('[name={name}]').focus()")
            b.call('Input.insertText', s, text=value)

    def press(popup, words):
        b.js(popup, f"[...document.querySelectorAll('button')].find(x=>x.innerText.includes({json.dumps(words)})).click()")
        time.sleep(2)

    def save_in_cofre():
        width, _ = cofre.size()
        cofre.click(width - 55, 28)  # Save, at the right end of the editor's header
        time.sleep(4)

    new, s = b.open(url('new.example'))
    _, text = b.click_extension(new)
    check('unknown site: explains how to save', 'To save a new one' in text, text)
    put(s, first='Ana', mail='ana@new.example', **{'pass': 'new-ñ"<pw>', 'again': 'different'})
    _, text = b.click_extension(new)
    check('passwords that differ: not offered', "aren't the same" in text and 'Save' not in text, text)
    b.js(s, "document.querySelector('[name=again]').value=''")
    put(s, again='new-ñ"<pw>')
    popup, text = b.click_extension(new)
    check('new login: offers to save it', 'Save this login' in text and 'ana@new.example' in text and 'Update' not in text, text)
    picture(b, popup, 'save')
    press(popup, 'Save as a new entry')
    cofre.picture(f'save-new-{which}.png')
    popup, _ = b.click_extension(new)
    press(popup, 'Save as a new entry')
    text = b.js(popup, "document.getElementById('main').innerText") if popup_open(b) else 'closed'
    check('a second one waits while the first is open', 'something else open' in text, text)
    save_in_cofre()
    _, text = b.click_extension(new)
    check('saved: Cofre now has it', 'already saved' in text, text)
    b.call('Page.reload', s)
    time.sleep(1.5)
    b.click_extension(new)
    f = fields(b, s)
    check('and fills it in', f['mail'] == 'ana@new.example' and f['pass'] == 'new-ñ"<pw>', f)

    t, s = b.open(url('change.shop.example'))
    put(s, a='shop-ñ"<pw>', b='changed', c='changed')
    popup, text = b.click_extension(t)
    check('changed password: offers to update the entry', 'Update “Shop”' in text, text)
    press(popup, 'Update')
    cofre.picture(f'save-update-{which}.png')
    save_in_cofre()
    t, s = b.open(url('signup.shop.example'))
    b.click_extension(t)
    check('updated: the new password is filled in', fields(b, s)['old'] == 'changed', fields(b, s))

    t, s = b.open(url('steps.example'))
    put(s, **{'pass': 'x'})
    _, text = b.click_extension(t)
    check('user name from an earlier step is found', 'kept@x.example' in text, text)

    t, s = b.open(url('mail.example'))
    put(s, user='WORK', **{'pass': 'work-pw'})
    _, text = b.click_extension(t)
    check('login Cofre already has: not offered again', 'already saved' in text and 'Update' not in text, text)


def popup_open(b):
    return any(t['url'].startswith(f'chrome-extension://{EXT_ID}/popup') for t in b.targets())


def picture(b, session, name):
    with open(os.path.join(WORK, f'{name}-{which}.png'), 'wb') as f:
        f.write(base64.b64decode(b.call('Page.captureScreenshot', session)['data']))


def direct_pipe():
    """Talks to Cofre's pipe straight from here, which Cofre must refuse."""
    sid = subprocess.run(['whoami', '/user', '/fo', 'csv', '/nh'], capture_output=True, text=True).stdout.split('"')[3]
    session = w.DWORD()
    ctypes.windll.kernel32.ProcessIdToSessionId(os.getpid(), ctypes.byref(session))
    try:
        with open(rf'\\.\pipe\CofreBrowser-{sid}-{session.value}', 'r+b', buffering=0) as p:
            m = b'{"type":"open"}'
            p.write(len(m).to_bytes(4, 'little') + m)
            return p.read(100).decode()
    except FileNotFoundError:
        return 'pipe not found'
    except OSError:
        return ''


if __name__ == '__main__':
    main()
