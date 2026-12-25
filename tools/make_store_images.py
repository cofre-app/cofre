"""Makes the Chrome Web Store pictures in store/images, using the extension's
own popup styles and texts and made-up sites.   python tools/make_store_images.py
"""
import html, json, os, subprocess, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHROME = r'C:\Program Files\Google\Chrome\Application\chrome.exe'
OUT = os.path.join(ROOT, 'store', 'images')
ICON = 'file:///' + os.path.join(ROOT, 'assets', 'app_icon.png').replace('\\', '/')
CSS = open(os.path.join(ROOT, 'extension', 'popup.css'), encoding='utf-8').read()
e = html.escape

WORDS = {
    'en': dict(fill='Fill in your login with one click', fill2='Only entries saved for this website are offered, and only when you click.',
               save='Save new logins as you go', save2='Cofre shows you the details first. Nothing is saved until you confirm.',
               page='Sign in', signup='Create your account', user='Email', password='Password', go='Continue',
               work='Work mail', home='Family mail', folder1='Work', folder2='Family'),
    'es': dict(fill='Completa tus datos de acceso con un clic', fill2='Solo se ofrecen entradas guardadas para este sitio web, y solo cuando haces clic.',
               save='Guarda tus nuevos datos de acceso', save2='Cofre te muestra los datos primero. No se guarda nada hasta que lo confirmes.',
               page='Iniciar sesión', signup='Crea tu cuenta', user='Correo', password='Contraseña', go='Continuar',
               work='Correo del trabajo', home='Correo familiar', folder1='Trabajo', folder2='Familia'),
}


def message(lang, key, arg=''):
    m = json.load(open(os.path.join(ROOT, 'extension', '_locales', lang, 'messages.json'), encoding='utf-8'))
    text = m[key]['message']
    for name in m[key].get('placeholders', {}):
        text = text.replace(f'${name.upper()}$', arg)
    return e(text)


def popup(body, height):
    doc = (f'<!doctype html><meta charset=utf-8><style>{CSS}</style><header><img src="{ICON}" width=20 height=20>'
           f'<strong>Cofre</strong></header><main>{body}</main>')
    return f'<iframe class=popup style="height:{height}px" srcdoc="{e(doc, quote=True)}"></iframe>'


def screenshot(title, text, host, heading, w, values, pop):
    return f'''<!doctype html><meta charset=utf-8><style>
*{{box-sizing:border-box}} body{{margin:0;width:1280px;height:800px;overflow:hidden;background:#2557d6;color:#fff;font-family:"Segoe UI",sans-serif;position:relative}}
h1{{font-size:44px;margin:44px 60px 6px;font-weight:700}} .sub{{font-size:22px;margin:0 60px;color:#dbe5ff}}
.win{{position:absolute;left:60px;right:60px;top:190px;bottom:-20px;background:#fff;border-radius:14px 14px 0 0;color:#1b2333;box-shadow:0 20px 60px #0005}}
.bar{{height:60px;background:#e9edf5;border-radius:14px 14px 0 0;display:flex;align-items:center;padding:0 20px;gap:14px}}
.addr{{flex:1;background:#fff;border-radius:20px;height:36px;padding:0 18px;font-size:17px;line-height:36px}} .bar img{{width:30px}}
.form{{position:absolute;left:110px;top:130px;width:400px;font-size:18px}} .form h2{{font-size:32px;margin:0 0 22px}}
.box{{border:1px solid #b9c2d0;border-radius:8px;height:48px;line-height:46px;padding:0 14px;margin:6px 0 18px}}
.go{{background:#1b2333;color:#fff;border-radius:8px;height:48px;line-height:48px;text-align:center;font-weight:600}}
.popup{{position:absolute;right:30px;top:62px;width:320px;border:0;border-radius:10px;background:#fff;box-shadow:0 10px 36px #0006;transform:scale(1.5);transform-origin:top right}}
</style><h1>{e(title)}</h1><p class=sub>{e(text)}</p><div class=win><div class=bar><div class=addr>{host}</div><img src="{ICON}"></div>
<div class=form><h2>{e(heading)}</h2>{e(w["user"])}<div class=box>{values[0]}</div>{e(w["password"])}<div class=box>{values[1]}</div><div class=go>{e(w["go"])}</div></div>{pop}</div>'''


TILE = f'''<!doctype html><meta charset=utf-8><body style="margin:0;width:440px;height:280px;background:#eef3ff;display:flex;align-items:center;justify-content:center;gap:24px;font:700 58px 'Segoe UI';color:#1b2333"><img src="{ICON}" width=130>Cofre'''


def render(name, page, width, height):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        source = os.path.join(tmp, 'page.html')
        open(source, 'w', encoding='utf-8').write(page)
        subprocess.run([CHROME, '--headless=new', '--allow-file-access-from-files', '--hide-scrollbars', '--force-device-scale-factor=1',
                        f'--user-data-dir={tmp}\\profile', f'--window-size={width},{height}',
                        f'--screenshot={os.path.join(OUT, name)}', 'file:///' + source.replace('\\', '/')],
                       check=True, capture_output=True, timeout=60)
    data = open(os.path.join(OUT, name), 'rb').read()
    size = int.from_bytes(data[16:20], 'big'), int.from_bytes(data[20:24], 'big')
    assert size == (width, height), (name, size)
    print(name, size)


os.makedirs(OUT, exist_ok=True)
for lang, w in WORDS.items():
    rows = ''.join(f'<li><button><span class=title>{e(a)}</span><span class=muted>{e(b)}</span></button></li>' for a, b in
                   ((w['home'], f'ana@mail.example · {w["folder2"]}'), (w['work'], f'ana.work@mail.example · {w["folder1"]}')))
    render(f'1-fill-{lang}.png', screenshot(w['fill'], w['fill2'], 'https://mail.example', w['page'], w, ('', ''),
           popup(f'<p class=muted>{message(lang, "choose", "mail.example")}</p><ul>{rows}</ul>', 205)), 1280, 800)
    render(f'2-save-{lang}.png', screenshot(w['save'], w['save2'], 'https://shop.example', w['signup'], w, ('ana@mail.example', '•' * 14),
           popup(f'<p>{message(lang, "saveQuestion")}</p><p class=muted>shop.example · ana@mail.example</p>'
                 f'<div class=buttons><button class=primary>{message(lang, "saveNew")}</button></div>', 172)), 1280, 800)
render('tile.png', TILE, 440, 280)
