# Cofre in the Chrome Web Store

Everything to paste into the developer dashboard. Fields in the order the
dashboard shows them; labels may differ slightly.

- Package: `build/store/cofre-extension-<version>.zip` (made by `tools/build_extension.ps1`)
- Pictures: `store/images/` (made by `tools/make_store_images.py`)
- Public web page: `store/index.html` and `store/privacy.html` (`tools/make_public_copy.py` prepares the public repository)

## Store listing

**Title and summary:** taken from the package.

**Category:** Tools (or the closest to it)

**Language:** English, then add Spanish

**Store icon:** `extension/icons/128.png`

**Small promo tile:** `store/images/tile.png`

**Screenshots, English:** `1-fill-en.png`, `2-save-en.png`

**Screenshots, Spanish:** `1-fill-es.png`, `2-save-es.png`

### Description, English

```
Fills in and saves logins with Cofre, a password manager for Windows that keeps your passwords in a file you control.

This extension only works together with the Cofre app on the same computer. On its own it does nothing.

HOW IT WORKS
• Open a login page and click the Cofre button, or press Alt+Shift+L. Cofre fills in the login saved for that website.
• Signing up somewhere? Type your new login and click the button to save it. Cofre shows you the details first.
• Changed a password? Update the entry the same way.

MADE TO BE CAREFUL
• Nothing happens until you click. The extension never reads pages in the background and never submits a form.
• Only entries saved for the website you are on are offered, so look-alike sites get nothing.
• It works only while Cofre is open and unlocked, and only after you allow the browser in Cofre.
• The extension stores no passwords and sends nothing over the internet. It talks only to the Cofre app on your computer.

Requires Windows 10 or 11 and the Cofre app.
```

### Description, Spanish

```
Completa y guarda datos de acceso con Cofre, un gestor de contraseñas para Windows que guarda tus contraseñas en un archivo que controlas tú.

Esta extensión solo funciona junto con la app Cofre en el mismo computador. Por sí sola no hace nada.

CÓMO FUNCIONA
• Abre una página de inicio de sesión y haz clic en el botón de Cofre, o presiona Alt+Shift+L. Cofre completa los datos guardados para ese sitio web.
• ¿Estás creando una cuenta? Escribe tus datos nuevos y haz clic en el botón para guardarlos. Cofre te los muestra primero.
• ¿Cambiaste una contraseña? Actualiza la entrada de la misma forma.

HECHA CON CUIDADO
• No pasa nada hasta que haces clic. La extensión nunca lee páginas en segundo plano ni envía formularios.
• Solo se ofrecen entradas guardadas para el sitio web en el que estás, así que los sitios falsos parecidos no reciben nada.
• Funciona solo mientras Cofre está abierto y desbloqueado, y solo después de que permitas el navegador en Cofre.
• La extensión no guarda contraseñas ni envía nada por internet. Solo se comunica con la app Cofre de tu computador.

Requiere Windows 10 u 11 y la app Cofre.
```

## Privacy

**Single purpose**

```
Fill in and save website logins with the Cofre password manager installed on the same computer, when the user clicks the extension's button.
```

**Why each permission is needed**

activeTab

```
When the user clicks the Cofre button, the extension needs the address of the current tab to ask Cofre for logins saved for that website, and access to that one page to fill in the login. It has no access to other tabs or to pages where the button was not clicked.
```

scripting

```
Used after the user clicks the button to find the user name and password boxes on the current page, fill in the login the user chose, or read a login the user typed there so it can be saved. The code is part of the extension package.
```

nativeMessaging

```
The extension keeps no passwords. It gets them from the Cofre app on the same computer, and hands new logins to it, through native messaging. This is the only thing it communicates with.
```

storage

```
Stores one random identifier so the Cofre app can recognise a browser the user has already allowed. No logins, passwords or website addresses are stored.
```

**Remote code:** No, I am not using remote code.

**Data usage:** tick these two, and nothing else:

- Personally identifiable information (user names are often email addresses)
- Authentication information

Google asks for this even when data never leaves the computer.

**Certifications:** all of them are true for Cofre: data is not sold, not used
for anything other than the single purpose, and not used for credit or lending.
Read each one before ticking it.

**Privacy policy URL:** `https://cofre-app.github.io/cofre/privacy.html`

## Distribution

- Payments: free
- Visibility: **Unlisted**
- Regions: all

## Test instructions

Replace the address in brackets first.

```
This extension works with the Cofre app for Windows (10 or 11).

1. Install Cofre from [https://github.com/cofre-app/cofre/releases/latest]. It is not code-signed, so Windows may ask: choose More info, then Run anyway.
2. Install the extension, then open Cofre and choose "Create a new vault". Any location and master password will do.
3. Open any website's sign-up or login page and type a made-up user name and password. Do not submit the form.
4. Click the Cofre button. Cofre asks whether to allow the browser: click Allow, go back to the page and click the Cofre button again.
5. Choose "Save as a new entry", then click Save in Cofre.
6. Reload the page and click the Cofre button. The login is filled in.

No account or payment is needed.
```

## Order of work

1. In the dashboard choose "Add new item" and upload the zip. This makes a draft; nothing is public.
2. Copy the item's ID: 32 letters, shown with the item and in the page's address.
3. Done for `cjdahemimdcejofolaodpoohkljlcooa`: it is in `allowed_origins` in
   `windows/bridge/dev.cofre.bridge.json`, next to the ID of the copy in the installer.
   Cofre 1.2.2 and later accept the store's copy; older versions refuse it.
4. Publish the public repository with its web page, and the new installer as a release.
5. Fill in the fields above and submit for review.
