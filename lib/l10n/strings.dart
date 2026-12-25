import 'package:material_ui/material_ui.dart';

import '../app/password_tools.dart';
import '../vault/entry_draft.dart';
import '../vault/folders.dart';
import '../vault/vault_repository.dart';

/// Fields of an entry, for "what changed" in the history.
enum EntryField { title, userName, password, website, notes, customFields }

/// Every piece of text the app shows. [EnStrings] and [EsStrings] must both
/// implement all of it, so a missing translation is a build error.
abstract class Strings {
  const Strings();

  static Strings of(BuildContext context) => Localizations.of<Strings>(context, Strings) ?? const EnStrings();

  static const supported = [Locale('en'), Locale('es')];

  static Strings forLocale(Locale locale) => locale.languageCode == 'es' ? const EsStrings() : const EnStrings();

  // General
  String get appName => 'Cofre';
  String get cancel;
  String get ok;
  String get close;
  String get copy;
  String get save;
  String get edit;
  String get rename;
  String get show;
  String get hide;
  String get back;
  String get backToEntries;
  String get settings;
  String get lock;
  String get showPassword;
  String get hidePassword;
  String get showPasswords;
  String get hidePasswords;
  String get masterPassword;
  String get passwordsDontMatch;

  // Start and unlock
  String get openYourVault;
  String get openVaultHint;
  String get openVaultFile;
  String get createNewVault;
  String get unlock;
  String get openDifferentVault;
  String openError(OpenVaultError e);

  // Create a vault
  String get createVaultTitle;
  String get createVaultHint;
  String get vaultFile;
  String get chooseWhereToSave;
  String get changeLocation;
  String get masterPasswordAgain;
  String get forgetWarning;
  String get createVault;
  String get suggestedFileName;
  String get saveDialogButton;
  String get keepassVault;
  String createError(CreateVaultError e);

  // Vault screen
  String get saved;
  String get savedStatus;
  String get savedWithMerge;
  String get saving;
  String get notSavedYet;
  String get trySavingAgain;
  String get couldntSave;
  String keptCopyAt(String path);
  String saveError(SaveVaultError e);
  String topLevel(String vaultName);
  String moveToBinTitle(String title);
  String get moveToBinBody;
  String get moveToBin;
  String get putBackWhere;
  String get putBack;
  String copied(String label, int seconds);
  String get clearNow;
  String get selectEntryHint;
  String get folders;
  String get allEntries;
  String get recycleBin;
  String get searchAllEntries;
  String get newEntryButton;
  String get noEntriesHere;
  String nothingMatches(String query);
  String get noTitle;
  String get userName;
  String get password;
  String get website;
  String get notes;
  /// Short "how long ago" for lists, like "5m" or "3w".
  String shortAge(Duration age);
  String changedAgo(Duration age);
  String get noEarlierVersions;
  String historyCount(int n);

  // Conflict copies made by a cloud sync service
  String conflictCopies(List<String> fileNames);
  String get combine;
  String get notNow;
  String combinedCopies(int n);

  // Browser extension
  String allowBrowserTitle(String browser);
  String allowBrowserBody(String browser);
  String loginFromBrowser(String browser, String site, {required bool isNew});
  String get allow;
  String get dontAllow;
  String get browsers;
  String get browsersNote;
  String get remove;
  String get noBrowsers;
  String allowedOn(String date);

  // Folders
  String get newFolder;
  String get createFolder;
  String get renameFolder;
  String get name;
  String get inside;
  String folderProblem(FolderNameProblem p, String name);

  // Entry editor
  String get newEntry;
  String get editEntry;
  String get title;
  String get folder;
  String get generate;
  String characters(int n);
  String get customFields;
  String get fieldName;
  String get fieldValue;
  String get hidden;
  String get removeField;
  String get addField;
  String get giveTitle;
  String draftProblem(DraftProblem p);
  String get discardTitle;
  String get discardBody;
  String get keepEditing;
  String get discard;
  String get history;
  String historyIntro(int? limit);
  String get view;
  String get restore;
  String versionFrom(String when);
  String loadedVersion(String when);
  String date(DateTime? t);
  String describeChange(List<EntryField> changed);

  // Generator
  String get generateTitle;
  String get newPasswordTooltip;
  String aboutBits(int bits);
  String get length;
  String get upperCase;
  String get lowerCase;
  String get digits;
  String get symbols;
  String get avoidLookAlikes;
  String get usePassword;
  String strength(Strength s);

  // Settings
  String get security;
  String get securityNote;
  String get clearClipboardAfter;
  String seconds(int n);
  String get lockAfterIdle;
  String minutes(int n);
  String get lockWithWindows;
  String get thisVault;
  String get thisVaultNote;
  String get file;
  String get mergeNote;
  String get changeMasterPassword;
  String get keepVersions;
  String versions(int n);
  String get lowerLimitNote;
  String get language;
  String get languageNote;
  String get sameAsWindows;

  // Change master password
  String get changeMasterPasswordTitle;
  String get currentMasterPassword;
  String get newMasterPassword;
  String get newMasterPasswordAgain;
  String get notCurrentPassword;
  String get sameAsCurrent;
  String get changePassword;
  String get changePasswordNote;
  String get passwordChanged;
}

class EnStrings extends Strings {
  const EnStrings();

  @override String get cancel => 'Cancel';
  @override String get ok => 'OK';
  @override String get close => 'Close';
  @override String get copy => 'Copy';
  @override String get save => 'Save';
  @override String get edit => 'Edit';
  @override String get rename => 'Rename';
  @override String get show => 'Show';
  @override String get hide => 'Hide';
  @override String get back => 'Back';
  @override String get backToEntries => 'Back to entries';
  @override String get settings => 'Settings';
  @override String get lock => 'Lock';
  @override String get showPassword => 'Show password';
  @override String get hidePassword => 'Hide password';
  @override String get showPasswords => 'Show passwords';
  @override String get hidePasswords => 'Hide passwords';
  @override String get masterPassword => 'Master password';
  @override String get passwordsDontMatch => 'The two passwords don\'t match.';

  @override String get openYourVault => 'Open your vault';
  @override String get openVaultHint =>
      'Choose your KeePass vault file (.kdbx), for example the one in your OneDrive, Google Drive or Dropbox folder.';
  @override String get openVaultFile => 'Open vault file…';
  @override String get createNewVault => 'Create a new vault…';
  @override String get unlock => 'Unlock';
  @override String get openDifferentVault => 'Open a different vault';
  @override
  String openError(OpenVaultError e) => switch (e) {
        OpenVaultError.wrongPassword => 'That master password didn\'t work. Try again.',
        OpenVaultError.notFound => 'The vault file is no longer there. It may have been moved or renamed.',
        OpenVaultError.notAVault => 'This file isn\'t a KeePass vault, or it is damaged.',
        OpenVaultError.unsupported => 'This vault uses a setting this app doesn\'t support yet.',
      };

  @override String get createVaultTitle => 'Create a new vault';
  @override String get createVaultHint =>
      'A KeePass vault file you can also open in KeePass. Save it in a cloud folder (OneDrive, Google Drive, Dropbox…) to use it on other devices.';
  @override String get vaultFile => 'Vault file';
  @override String get chooseWhereToSave => 'Choose where to save…';
  @override String get changeLocation => 'Change…';
  @override String get masterPasswordAgain => 'Master password again';
  @override String get forgetWarning =>
      'Nobody can recover this password if you forget it, not even with this app. '
      'Choose one you will remember, or write it down and keep it somewhere safe.';
  @override String get createVault => 'Create vault';
  @override String get suggestedFileName => 'Passwords.kdbx';
  @override String get saveDialogButton => 'Choose';
  @override String get keepassVault => 'KeePass vault';
  @override
  String createError(CreateVaultError e) => switch (e) {
        CreateVaultError.alreadyExists =>
          'A file with that name is already there. Choose another name, so nothing gets overwritten.',
        CreateVaultError.writeFailed => 'The new vault couldn\'t be written there. Check the folder and try again.',
      };

  @override String get saved => 'Saved.';
  @override String get savedStatus => 'Saved';
  @override String get savedWithMerge => 'Saved. Changes from another device were combined in.';
  @override String get saving => 'Saving…';
  @override String get notSavedYet => 'Not saved yet';
  @override String get trySavingAgain => 'Try saving again';
  @override String get couldntSave => 'Couldn\'t save';
  @override String keptCopyAt(String path) => 'A copy with your changes was kept here, so nothing is lost:\n$path';
  @override
  String saveError(SaveVaultError e) => switch (e) {
        SaveVaultError.fileMissing => 'The vault file is no longer where it was opened from, so nothing was saved. '
            'It may have been moved or renamed.',
        SaveVaultError.passwordChangedElsewhere =>
          'The vault was changed on another device with a different master password, '
              'so the changes can\'t be combined. Nothing was saved.',
        SaveVaultError.unreadableOnDisk =>
          'The vault file on disk was changed and can\'t be read any more, so nothing was saved.',
        SaveVaultError.checkFailed =>
          'The app checked the new copy before saving and it didn\'t match. Nothing was saved.',
        SaveVaultError.writeFailed =>
          'The vault file couldn\'t be written. It may be open in another program or locked by your cloud sync service. '
              'Nothing was saved. Try again in a moment.',
      };
  @override String topLevel(String vaultName) => '$vaultName (top level)';
  @override String moveToBinTitle(String title) => 'Move "$title" to the recycle bin?';
  @override String get moveToBinBody => 'You can get it back from the recycle bin later.';
  @override String get moveToBin => 'Move to recycle bin';
  @override String get putBackWhere => 'Put it back in which folder?';
  @override String get putBack => 'Put back';
  @override String copied(String label, int seconds) => '$label copied. Clipboard clears in $seconds s.';
  @override String get clearNow => 'Clear now';
  @override String get selectEntryHint => 'Select an entry to see its details.';
  @override String get folders => 'FOLDERS';
  @override String get allEntries => 'All entries';
  @override String get recycleBin => 'Recycle bin';
  @override String get searchAllEntries => 'Search all entries';
  @override String get newEntryButton => '+ New';
  @override String get noEntriesHere => 'No entries here.';
  @override String nothingMatches(String query) => 'Nothing matches "$query".';
  @override String get noTitle => '(no title)';
  @override String get userName => 'User name';
  @override String get password => 'Password';
  @override String get website => 'Website';
  @override String get notes => 'Notes';
  @override
  String shortAge(Duration d) {
    if (d.inMinutes < 1) return 'now';
    if (d.inHours < 1) return '${d.inMinutes}m';
    if (d.inDays < 1) return '${d.inHours}h';
    if (d.inDays < 7) return '${d.inDays}d';
    if (d.inDays < 30) return '${d.inDays ~/ 7}w';
    if (d.inDays < 365) return '${d.inDays ~/ 30}mo';
    return '${d.inDays ~/ 365}y';
  }
  @override
  String changedAgo(Duration d) => d.inMinutes < 1 ? 'changed just now' : 'changed ${shortAge(d)} ago';
  @override String get noEarlierVersions => 'No earlier versions yet.';
  @override String historyCount(int n) => 'History: $n earlier version${n == 1 ? '' : 's'}.';

  @override
  String conflictCopies(List<String> fileNames) => fileNames.length == 1
      ? 'Your cloud sync service made a second copy of this vault, ${fileNames.single}, '
          'probably because two devices saved at about the same time. '
          'Combine it into this vault so no changes are lost? The copy is then moved to this app\'s backups.'
      : 'Your cloud sync service made ${fileNames.length} extra copies of this vault (${fileNames.join(', ')}), '
          'probably because devices saved at about the same time. '
          'Combine them into this vault so no changes are lost? The copies are then moved to this app\'s backups.';
  @override String get combine => 'Combine';
  @override String get notNow => 'Not now';
  @override
  String combinedCopies(int n) =>
      'Combined and saved. The ${n == 1 ? 'copy was' : 'copies were'} moved to this app\'s backups.';
  @override String allowBrowserTitle(String browser) => 'Let $browser fill in your logins?';
  @override
  String allowBrowserBody(String browser) =>
      'The Cofre extension in $browser wants to fill in user names and passwords. '
      'It can only ask for entries whose website matches the page you are on, and only while this vault is unlocked. '
      'It can also offer logins to save, which you always confirm here.\n\n'
      'Allow this only if you just clicked the Cofre button in $browser. Then go back and click the button again.';
  @override
  String loginFromBrowser(String browser, String site, {required bool isNew}) => isNew
      ? 'Login for $site from $browser. Check the details, then click Save. Nothing is saved until you do.'
      : 'New password for $site from $browser. Click Save to replace the old one, which stays in this entry\'s history.';
  @override String get allow => 'Allow';
  @override String get dontAllow => 'Don\'t allow';
  @override String get browsers => 'Browsers';
  @override String get browsersNote => 'Browsers on this computer that may fill in logins from Cofre.';
  @override String get remove => 'Remove';
  @override String get noBrowsers => 'None yet. Click the Cofre button in your browser to connect it.';
  @override String allowedOn(String date) => 'Allowed on $date';
  @override String get newFolder => 'New folder';
  @override String get createFolder => 'Create folder';
  @override String get renameFolder => 'Rename folder';
  @override String get name => 'Name';
  @override String get inside => 'Inside';
  @override
  String folderProblem(FolderNameProblem p, String name) => switch (p) {
        FolderNameProblem.empty => 'Give the folder a name.',
        FolderNameProblem.taken => 'There is already a folder called "$name" there.',
      };

  @override String get newEntry => 'New entry';
  @override String get editEntry => 'Edit entry';
  @override String get title => 'Title';
  @override String get folder => 'Folder';
  @override String get generate => 'Generate…';
  @override String characters(int n) => '$n characters';
  @override String get customFields => 'Custom fields';
  @override String get fieldName => 'Name';
  @override String get fieldValue => 'Value';
  @override String get hidden => 'Hidden';
  @override String get removeField => 'Remove field';
  @override String get addField => '+ Add field';
  @override String get giveTitle => 'Give the entry a title.';
  @override
  String draftProblem(DraftProblem p) => switch (p.kind) {
        DraftProblemKind.missingName => 'Every custom field needs a name.',
        DraftProblemKind.standardName => '"${p.name}" is already a standard field. Pick another name.',
        DraftProblemKind.duplicate => 'Two custom fields are both called "${p.name}".',
      };
  @override String get discardTitle => 'Discard your changes?';
  @override String get discardBody => 'What you changed in this entry hasn\'t been saved.';
  @override String get keepEditing => 'Keep editing';
  @override String get discard => 'Discard';
  @override String get history => 'History';
  @override
  String historyIntro(int? limit) =>
      'Every save keeps the previous version. The newest ${limit == null ? 'all' : '$limit'} are kept.';
  @override String get view => 'View';
  @override String get restore => 'Restore';
  @override String versionFrom(String when) => 'Version from $when';
  @override
  String loadedVersion(String when) =>
      'Loaded the version from $when. Press Save to make it the current one, or Cancel to leave the entry as it was.';
  @override
  String date(DateTime? t) {
    if (t == null) return 'unknown date';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${months[t.month - 1]} ${t.year}, ${_time(t)}';
  }
  @override
  String describeChange(List<EntryField> changed) {
    if (changed.isEmpty) return 'Saved with no field changes';
    final names = [
      for (final f in changed)
        switch (f) {
          EntryField.title => 'title',
          EntryField.userName => 'user name',
          EntryField.password => 'password',
          EntryField.website => 'website',
          EntryField.notes => 'notes',
          EntryField.customFields => 'custom fields',
        },
    ];
    final text = _joinAnd(names, 'and');
    return '${text[0].toUpperCase()}${text.substring(1)} changed';
  }

  @override String get generateTitle => 'Generate a password';
  @override String get newPasswordTooltip => 'New password';
  @override String aboutBits(int bits) => 'about $bits bits';
  @override String get length => 'Length';
  @override String get upperCase => 'Upper case (A–Z)';
  @override String get lowerCase => 'Lower case (a–z)';
  @override String get digits => 'Digits (0–9)';
  @override String get symbols => 'Symbols (!#\$%…)';
  @override String get avoidLookAlikes => 'Avoid look-alike characters (l, 1, O, 0)';
  @override String get usePassword => 'Use this password';
  @override
  String strength(Strength s) => switch (s) {
        Strength.empty => '',
        Strength.weak => 'Weak',
        Strength.fair => 'Fair',
        Strength.good => 'Good',
        Strength.strong => 'Strong',
      };

  @override String get security => 'Security';
  @override String get securityNote => 'These apply to every vault you open on this computer.';
  @override String get clearClipboardAfter => 'Clear clipboard after';
  @override String seconds(int n) => '$n seconds';
  @override String get lockAfterIdle => 'Lock after no activity for';
  @override String minutes(int n) => n == 1 ? '1 minute' : '$n minutes';
  @override String get lockWithWindows => 'Lock when Windows locks or sleeps';
  @override String get thisVault => 'This vault';
  @override String get thisVaultNote => 'Saved inside the vault file, so KeePass and your other devices use them too.';
  @override String get file => 'File';
  @override String get mergeNote => 'Changes from other devices are combined in when you save.';
  @override String get changeMasterPassword => 'Change master password…';
  @override String get keepVersions => 'Keep earlier versions of each entry';
  @override
  String versions(int n) => switch (n) { -1 => 'No limit', 0 => 'None', 1 => '1 version', _ => '$n versions' };
  @override String get lowerLimitNote => 'A lower limit is applied to each entry the next time it is changed.';
  @override String get language => 'Language';
  @override String get languageNote => 'For this app on this computer.';
  @override String get sameAsWindows => 'Same as Windows';

  @override String get changeMasterPasswordTitle => 'Change master password';
  @override String get currentMasterPassword => 'Current master password';
  @override String get newMasterPassword => 'New master password';
  @override String get newMasterPasswordAgain => 'New master password again';
  @override String get notCurrentPassword => 'That isn\'t the current master password.';
  @override String get sameAsCurrent => 'The new password is the same as the current one.';
  @override String get changePassword => 'Change password';
  @override
  String get changePasswordNote =>
      'Your other devices will ask for the new password the next time they open this vault. '
      'Backup copies made before now still open with the old password.';
  @override String get passwordChanged => 'Master password changed. Use the new one from now on.';
}

class EsStrings extends Strings {
  const EsStrings();

  @override String get cancel => 'Cancelar';
  @override String get ok => 'Aceptar';
  @override String get close => 'Cerrar';
  @override String get copy => 'Copiar';
  @override String get save => 'Guardar';
  @override String get edit => 'Editar';
  @override String get rename => 'Cambiar nombre';
  @override String get show => 'Mostrar';
  @override String get hide => 'Ocultar';
  @override String get back => 'Volver';
  @override String get backToEntries => 'Volver a las entradas';
  @override String get settings => 'Configuración';
  @override String get lock => 'Bloquear';
  @override String get showPassword => 'Mostrar contraseña';
  @override String get hidePassword => 'Ocultar contraseña';
  @override String get showPasswords => 'Mostrar contraseñas';
  @override String get hidePasswords => 'Ocultar contraseñas';
  @override String get masterPassword => 'Contraseña maestra';
  @override String get passwordsDontMatch => 'Las dos contraseñas no coinciden.';

  @override String get openYourVault => 'Abre tu bóveda';
  @override String get openVaultHint =>
      'Elige el archivo de tu bóveda de KeePass (.kdbx), por ejemplo el que está en tu carpeta de OneDrive, Google Drive o Dropbox.';
  @override String get openVaultFile => 'Abrir archivo de bóveda…';
  @override String get createNewVault => 'Crear una bóveda nueva…';
  @override String get unlock => 'Desbloquear';
  @override String get openDifferentVault => 'Abrir otra bóveda';
  @override
  String openError(OpenVaultError e) => switch (e) {
        OpenVaultError.wrongPassword => 'Esa contraseña maestra no funcionó. Inténtalo de nuevo.',
        OpenVaultError.notFound => 'El archivo de la bóveda ya no está ahí. Puede que se haya movido o cambiado de nombre.',
        OpenVaultError.notAVault => 'Este archivo no es una bóveda de KeePass, o está dañado.',
        OpenVaultError.unsupported => 'Esta bóveda usa una configuración que esta app todavía no admite.',
      };

  @override String get createVaultTitle => 'Crear una bóveda nueva';
  @override String get createVaultHint =>
      'Un archivo de bóveda de KeePass que también puedes abrir en KeePass. '
      'Guárdala en una carpeta en la nube (OneDrive, Google Drive, Dropbox…) para usarla en otros dispositivos.';
  @override String get vaultFile => 'Archivo de la bóveda';
  @override String get chooseWhereToSave => 'Elegir dónde guardarla…';
  @override String get changeLocation => 'Cambiar…';
  @override String get masterPasswordAgain => 'Repite la contraseña maestra';
  @override String get forgetWarning =>
      'Nadie puede recuperar esta contraseña si la olvidas, ni siquiera con esta app. '
      'Elige una que vayas a recordar, o anótala y guárdala en un lugar seguro.';
  @override String get createVault => 'Crear bóveda';
  @override String get suggestedFileName => 'Contraseñas.kdbx';
  @override String get saveDialogButton => 'Elegir';
  @override String get keepassVault => 'Bóveda de KeePass';
  @override
  String createError(CreateVaultError e) => switch (e) {
        CreateVaultError.alreadyExists =>
          'Ya existe un archivo con ese nombre. Elige otro nombre para no sobrescribir nada.',
        CreateVaultError.writeFailed => 'No se pudo crear la bóveda ahí. Revisa la carpeta e inténtalo de nuevo.',
      };

  @override String get saved => 'Guardado.';
  @override String get savedStatus => 'Guardado';
  @override String get savedWithMerge => 'Guardado. Se incorporaron cambios hechos en otro dispositivo.';
  @override String get saving => 'Guardando…';
  @override String get notSavedYet => 'Sin guardar';
  @override String get trySavingAgain => 'Intentar guardar de nuevo';
  @override String get couldntSave => 'No se pudo guardar';
  @override
  String keptCopyAt(String path) => 'Se guardó una copia con tus cambios aquí, así que no se perdió nada:\n$path';
  @override
  String saveError(SaveVaultError e) => switch (e) {
        SaveVaultError.fileMissing =>
          'El archivo de la bóveda ya no está donde se abrió, así que no se guardó nada. '
              'Puede que se haya movido o cambiado de nombre.',
        SaveVaultError.passwordChangedElsewhere =>
          'La bóveda se modificó en otro dispositivo con otra contraseña maestra, '
              'así que los cambios no se pueden combinar. No se guardó nada.',
        SaveVaultError.unreadableOnDisk =>
          'El archivo de la bóveda cambió en el disco y ya no se puede leer, así que no se guardó nada.',
        SaveVaultError.checkFailed =>
          'La app revisó la copia nueva antes de guardarla y no coincidía. No se guardó nada.',
        SaveVaultError.writeFailed =>
          'No se pudo escribir el archivo de la bóveda. Puede que esté abierto en otro programa o bloqueado por tu servicio de sincronización en la nube. '
              'No se guardó nada. Vuelve a intentarlo en un momento.',
      };
  @override String topLevel(String vaultName) => '$vaultName (nivel superior)';
  @override String moveToBinTitle(String title) => '¿Mover «$title» a la papelera?';
  @override String get moveToBinBody => 'Podrás recuperarla de la papelera más tarde.';
  @override String get moveToBin => 'Mover a la papelera';
  @override String get putBackWhere => '¿En qué carpeta la devuelvo?';
  @override String get putBack => 'Restaurar';
  @override
  String copied(String label, int seconds) => '$label copiado. El portapapeles se borra en $seconds s.';
  @override String get clearNow => 'Borrar ahora';
  @override String get selectEntryHint => 'Selecciona una entrada para ver sus datos.';
  @override String get folders => 'CARPETAS';
  @override String get allEntries => 'Todas las entradas';
  @override String get recycleBin => 'Papelera';
  @override String get searchAllEntries => 'Buscar en todas las entradas';
  @override String get newEntryButton => '+ Nueva';
  @override String get noEntriesHere => 'No hay entradas aquí.';
  @override String nothingMatches(String query) => 'Nada coincide con «$query».';
  @override String get noTitle => '(sin título)';
  @override String get userName => 'Usuario';
  @override String get password => 'Contraseña';
  @override String get website => 'Sitio web';
  @override String get notes => 'Notas';
  @override
  String shortAge(Duration d) {
    if (d.inMinutes < 1) return 'ahora';
    if (d.inHours < 1) return '${d.inMinutes} min';
    if (d.inDays < 1) return '${d.inHours} h';
    if (d.inDays < 7) return '${d.inDays} d';
    if (d.inDays < 30) return '${d.inDays ~/ 7} sem';
    if (d.inDays < 365) return '${d.inDays ~/ 30} mes';
    return '${d.inDays ~/ 365} a';
  }
  @override
  String changedAgo(Duration d) {
    if (d.inMinutes < 1) return 'modificada hace un momento';
    final String age;
    if (d.inHours < 1) {
      age = '${d.inMinutes} min';
    } else if (d.inDays < 1) {
      age = '${d.inHours} h';
    } else if (d.inDays < 7) {
      age = d.inDays == 1 ? '1 día' : '${d.inDays} días';
    } else if (d.inDays < 30) {
      final w = d.inDays ~/ 7;
      age = w == 1 ? '1 semana' : '$w semanas';
    } else if (d.inDays < 365) {
      final m = d.inDays ~/ 30;
      age = m == 1 ? '1 mes' : '$m meses';
    } else {
      final y = d.inDays ~/ 365;
      age = y == 1 ? '1 año' : '$y años';
    }
    return 'modificada hace $age';
  }
  @override String get noEarlierVersions => 'Todavía no hay versiones anteriores.';
  @override
  String historyCount(int n) => 'Historial: $n ${n == 1 ? 'versión anterior' : 'versiones anteriores'}.';

  @override
  String conflictCopies(List<String> fileNames) => fileNames.length == 1
      ? 'Tu servicio de sincronización en la nube creó una segunda copia de esta bóveda, ${fileNames.single}, '
          'probablemente porque dos dispositivos guardaron casi al mismo tiempo. '
          '¿La combino con esta bóveda para que no se pierda ningún cambio? Después la copia se mueve a las copias de seguridad de esta app.'
      : 'Tu servicio de sincronización en la nube creó ${fileNames.length} copias extra de esta bóveda (${fileNames.join(', ')}), '
          'probablemente porque varios dispositivos guardaron casi al mismo tiempo. '
          '¿Las combino con esta bóveda para que no se pierda ningún cambio? Después las copias se mueven a las copias de seguridad de esta app.';
  @override String get combine => 'Combinar';
  @override String get notNow => 'Ahora no';
  @override
  String combinedCopies(int n) =>
      'Combinado y guardado. ${n == 1 ? 'La copia se movió' : 'Las copias se movieron'} a las copias de seguridad de esta app.';
  @override String allowBrowserTitle(String browser) => '¿Permitir que $browser complete tus datos de acceso?';
  @override
  String allowBrowserBody(String browser) =>
      'La extensión de Cofre en $browser quiere completar nombres de usuario y contraseñas. '
      'Solo puede pedir entradas cuyo sitio web coincida con la página que estás viendo, y solo mientras esta bóveda esté abierta. '
      'También puede proponer guardar datos de acceso, que siempre confirmas aquí.\n\n'
      'Permítelo solo si acabas de hacer clic en el botón de Cofre en $browser. Después vuelve y haz clic en el botón otra vez.';
  @override
  String loginFromBrowser(String browser, String site, {required bool isNew}) => isNew
      ? 'Datos de acceso de $site desde $browser. Revísalos y haz clic en Guardar. No se guarda nada hasta que lo hagas.'
      : 'Contraseña nueva de $site desde $browser. Haz clic en Guardar para reemplazar la anterior, que queda en el historial de esta entrada.';
  @override String get allow => 'Permitir';
  @override String get dontAllow => 'No permitir';
  @override String get browsers => 'Navegadores';
  @override String get browsersNote => 'Navegadores de este computador que pueden completar datos de acceso desde Cofre.';
  @override String get remove => 'Quitar';
  @override String get noBrowsers => 'Ninguno todavía. Haz clic en el botón de Cofre en tu navegador para conectarlo.';
  @override String allowedOn(String date) => 'Permitido el $date';
  @override String get newFolder => 'Nueva carpeta';
  @override String get createFolder => 'Crear carpeta';
  @override String get renameFolder => 'Cambiar nombre de la carpeta';
  @override String get name => 'Nombre';
  @override String get inside => 'Dentro de';
  @override
  String folderProblem(FolderNameProblem p, String name) => switch (p) {
        FolderNameProblem.empty => 'Ponle un nombre a la carpeta.',
        FolderNameProblem.taken => 'Ya hay una carpeta llamada «$name» ahí.',
      };

  @override String get newEntry => 'Nueva entrada';
  @override String get editEntry => 'Editar entrada';
  @override String get title => 'Título';
  @override String get folder => 'Carpeta';
  @override String get generate => 'Generar…';
  @override String characters(int n) => n == 1 ? '1 carácter' : '$n caracteres';
  @override String get customFields => 'Campos personalizados';
  @override String get fieldName => 'Nombre';
  @override String get fieldValue => 'Valor';
  @override String get hidden => 'Oculto';
  @override String get removeField => 'Quitar campo';
  @override String get addField => '+ Agregar campo';
  @override String get giveTitle => 'Ponle un título a la entrada.';
  @override
  String draftProblem(DraftProblem p) => switch (p.kind) {
        DraftProblemKind.missingName => 'Cada campo personalizado necesita un nombre.',
        DraftProblemKind.standardName => '«${p.name}» ya es un campo estándar. Elige otro nombre.',
        DraftProblemKind.duplicate => 'Hay dos campos personalizados llamados «${p.name}».',
      };
  @override String get discardTitle => '¿Descartar tus cambios?';
  @override String get discardBody => 'Lo que cambiaste en esta entrada no se ha guardado.';
  @override String get keepEditing => 'Seguir editando';
  @override String get discard => 'Descartar';
  @override String get history => 'Historial';
  @override
  String historyIntro(int? limit) => limit == null
      ? 'Cada vez que guardas se conserva la versión anterior. Se conservan todas.'
      : 'Cada vez que guardas se conserva la versión anterior. Se conservan las $limit más recientes.';
  @override String get view => 'Ver';
  @override String get restore => 'Restaurar';
  @override String versionFrom(String when) => 'Versión del $when';
  @override
  String loadedVersion(String when) =>
      'Se cargó la versión del $when. Pulsa Guardar para que sea la actual, '
      'o Cancelar para dejar la entrada como estaba.';
  @override
  String date(DateTime? t) {
    if (t == null) return 'fecha desconocida';
    const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sept', 'oct', 'nov', 'dic'];
    return '${t.day} ${months[t.month - 1]} ${t.year}, ${_time(t)}';
  }
  @override
  String describeChange(List<EntryField> changed) {
    if (changed.isEmpty) return 'Guardada sin cambios en los campos';
    if (changed.length == 1) {
      return switch (changed.single) {
        EntryField.title => 'Cambió el título',
        EntryField.userName => 'Cambió el usuario',
        EntryField.password => 'Cambió la contraseña',
        EntryField.website => 'Cambió el sitio web',
        EntryField.notes => 'Cambiaron las notas',
        EntryField.customFields => 'Cambiaron los campos personalizados',
      };
    }
    final names = [
      for (final f in changed)
        switch (f) {
          EntryField.title => 'título',
          EntryField.userName => 'usuario',
          EntryField.password => 'contraseña',
          EntryField.website => 'sitio web',
          EntryField.notes => 'notas',
          EntryField.customFields => 'campos personalizados',
        },
    ];
    return 'Cambios en: ${_joinAnd(names, 'y')}';
  }

  @override String get generateTitle => 'Generar una contraseña';
  @override String get newPasswordTooltip => 'Otra contraseña';
  @override String aboutBits(int bits) => 'unos $bits bits';
  @override String get length => 'Largo';
  @override String get upperCase => 'Mayúsculas (A–Z)';
  @override String get lowerCase => 'Minúsculas (a–z)';
  @override String get digits => 'Números (0–9)';
  @override String get symbols => 'Símbolos (!#\$%…)';
  @override String get avoidLookAlikes => 'Evitar caracteres parecidos (l, 1, O, 0)';
  @override String get usePassword => 'Usar esta contraseña';
  @override
  String strength(Strength s) => switch (s) {
        Strength.empty => '',
        Strength.weak => 'Débil',
        Strength.fair => 'Aceptable',
        Strength.good => 'Buena',
        Strength.strong => 'Fuerte',
      };

  @override String get security => 'Seguridad';
  @override String get securityNote => 'Se aplican a todas las bóvedas que abras en este computador.';
  @override String get clearClipboardAfter => 'Borrar el portapapeles después de';
  @override String seconds(int n) => '$n segundos';
  @override String get lockAfterIdle => 'Bloquear tras estar inactiva';
  @override String minutes(int n) => n == 1 ? '1 minuto' : '$n minutos';
  @override String get lockWithWindows => 'Bloquear cuando Windows se bloquea o suspende';
  @override String get thisVault => 'Esta bóveda';
  @override
  String get thisVaultNote =>
      'Se guardan dentro del archivo de la bóveda, así que KeePass y tus otros dispositivos también los usan.';
  @override String get file => 'Archivo';
  @override String get mergeNote => 'Los cambios hechos en otros dispositivos se combinan al guardar.';
  @override String get changeMasterPassword => 'Cambiar la contraseña maestra…';
  @override String get keepVersions => 'Versiones anteriores que se guardan de cada entrada';
  @override
  String versions(int n) =>
      switch (n) { -1 => 'Sin límite', 0 => 'Ninguna', 1 => '1 versión', _ => '$n versiones' };
  @override
  String get lowerLimitNote => 'Un límite menor se aplica a cada entrada la próxima vez que se modifique.';
  @override String get language => 'Idioma';
  @override String get languageNote => 'Para esta app en este computador.';
  @override String get sameAsWindows => 'El mismo de Windows';

  @override String get changeMasterPasswordTitle => 'Cambiar la contraseña maestra';
  @override String get currentMasterPassword => 'Contraseña maestra actual';
  @override String get newMasterPassword => 'Nueva contraseña maestra';
  @override String get newMasterPasswordAgain => 'Repite la nueva contraseña maestra';
  @override String get notCurrentPassword => 'Esa no es la contraseña maestra actual.';
  @override String get sameAsCurrent => 'La nueva contraseña es igual a la actual.';
  @override String get changePassword => 'Cambiar contraseña';
  @override
  String get changePasswordNote =>
      'Tus otros dispositivos pedirán la nueva contraseña la próxima vez que abran esta bóveda. '
      'Las copias de seguridad hechas antes de ahora se siguen abriendo con la contraseña anterior.';
  @override String get passwordChanged => 'Se cambió la contraseña maestra. Desde ahora usa la nueva.';
}

String _time(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}';
}

String _joinAnd(List<String> items, String and) =>
    items.length == 1 ? items.single : '${items.sublist(0, items.length - 1).join(', ')} $and ${items.last}';

/// Loads [Strings] for the app's locale.
class StringsDelegate extends LocalizationsDelegate<Strings> {
  const StringsDelegate();

  @override
  bool isSupported(Locale locale) => true; // anything else falls back to English

  @override
  Future<Strings> load(Locale locale) async => Strings.forLocale(locale);

  @override
  bool shouldReload(StringsDelegate old) => false;
}
