// Runs inside the web page (chrome.scripting.executeScript copies this one
// function there), so it can't use anything defined outside it.
//
// With no login given it only looks: which boxes does this page have, and what
// login has the user typed there?
// With one, it fills the boxes in. It never submits the form.
export function onPage(expectedOrigin, login) {
  // self.origin, unlike location.origin, is "null" for sandboxed frames.
  if (self.origin !== expectedOrigin) return null;

  const inputs = [];
  const collect = (root) => {
    for (const el of root.querySelectorAll('*')) {
      if (el instanceof HTMLInputElement) inputs.push(el);
      if (el.shadowRoot) collect(el.shadowRoot);
    }
  };
  collect(document);

  const usable = (el) => {
    if (el.disabled || el.readOnly) return false;
    const box = el.getBoundingClientRect();
    return box.width >= 20 && box.height >= 8 &&
      el.checkVisibility({ opacityProperty: true, visibilityProperty: true });
  };
  const auto = (el) => (el.getAttribute('autocomplete') || '').toLowerCase();
  const words = (el) => [el.name, el.id, el.placeholder, el.getAttribute('aria-label'),
    ...[...(el.labels || [])].map((l) => l.textContent)].join(' ').toLowerCase();
  const focused = (() => {
    let el = document.activeElement;
    while (el?.shadowRoot?.activeElement) el = el.shadowRoot.activeElement;
    return el;
  })();

  const visible = inputs.filter(usable);

  // The password box: not one for choosing a new password, if we can tell.
  const passwords = visible.filter((el) => el.type === 'password' && !auto(el).includes('one-time-code'));
  const current = passwords.filter((el) => !auto(el).includes('new-password'));
  const password = passwords.find((el) => el === focused) ||
    current.find((el) => auto(el).includes('current-password')) || current[0] || passwords[0] || null;

  // The user name box that goes with a password box (or with none).
  const notUser = /search|buscar|busca|newsletter|subscri|suscri|coupon|cup[oó]n|captcha|otp|one.?time|c[oó]digo|first.?name|last.?name|apellido/;
  const isUser = /user|usuario|login|log.?in|e-?mail|correo|account|cuenta|identifier|\brut\b|\bdni\b|phone|tel[eé]fono|member/;
  const texts = visible.filter((el) => ['text', 'email', 'tel'].includes(el.type) &&
    !notUser.test(words(el)) && !auto(el).includes('one-time-code'));
  const hinted = (el) => /username|email/.test(auto(el)) || el.type === 'email' || isUser.test(words(el));
  const userFor = (password) => {
    if (password) {
      const before = texts.filter((el) => el.form === password.form &&
        inputs.indexOf(el) < inputs.indexOf(password));
      return before.filter((el) => auto(el).includes('username')).pop() || before.filter(hinted).pop() ||
        (password.form ? before.pop() : null) || null;
    }
    // First step of a login that asks for the password on the next page.
    const likely = texts.filter((el) => hinted(el) &&
      !/newsletter|subscri|suscri|search/.test(`${el.form?.id} ${el.form?.className} ${el.form?.getAttribute('action')}`.toLowerCase()));
    return likely.find((el) => el === focused) || likely.find((el) => auto(el).includes('username')) || likely[0] || null;
  };
  const user = userFor(password);

  // What the user typed: the login to save, if any.
  const readTyped = () => {
    // A password box shown as text ("show password") only counts if marked as one.
    const isPassword = (el) => el.type === 'password' || (el.type === 'text' && /(current|new)-password/.test(auto(el)));
    let typed = visible.filter((el) => isPassword(el) && el.value && !auto(el).includes('one-time-code'));
    if (!typed.length) return null;
    const { form } = typed.find((el) => el === focused) || typed[0];
    typed = typed.filter((el) => el.form === form);
    const first = typed[0];
    // Changing a password: the old one is not the one to save.
    const isOld = (el) => auto(el).includes('current-password') ||
      (!auto(el).includes('new-password') && /\bold|current|actual|anterior/.test(words(el)));
    const chosen = typed.filter((el) => !isOld(el));
    if (chosen.length) typed = chosen;
    const value = typed[typed.length - 1].value;
    // "Password" and "repeat password" must agree. Three: the first is the old one.
    const same = typed.every((el) => el.value === value) || (typed.length === 3 && typed[1].value === value);
    if (!same) return { differ: true };
    // Sites that ask for the name on an earlier step often keep it in a hidden box.
    const kept = inputs.find((el) => el.form === form && el.value && el.type !== 'password' && auto(el).includes('username'));
    return { user: (userFor(first)?.value || kept?.value || '').trim(), password: value };
  };

  if (!login) {
    return {
      user: !!user, password: !!password, typed: readTyped(),
      focused: !!focused && (focused === user || focused === password),
    };
  }

  const type = (el, value) => {
    el.focus();
    // The browser's own setter, so frameworks that replace it notice the change.
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, value);
    el.dispatchEvent(new InputEvent('input', { bubbles: true, composed: true, inputType: 'insertText' }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
    return el.value === value;
  };
  const done = { user: false, password: false };
  if (user && login.user) done.user = type(user, login.user);
  if (password && login.password) done.password = type(password, login.password);
  return done;
}
