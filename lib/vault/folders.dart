import 'package:kdbx/kdbx.dart';

enum FolderNameProblem { empty, taken }

/// Checks a folder name. Returns what is wrong, or null when it is fine.
/// [renaming] is the folder being renamed, so its own name doesn't count.
FolderNameProblem? checkFolderName(String name, KdbxGroup parent, {KdbxGroup? renaming}) {
  final n = name.trim();
  if (n.isEmpty) return FolderNameProblem.empty;
  final taken = parent.groups.any(
    (g) => !identical(g, renaming) && (g.name.get() ?? '').trim().toLowerCase() == n.toLowerCase(),
  );
  return taken ? FolderNameProblem.taken : null;
}

/// Adds a folder called [name] inside [parent].
KdbxGroup createFolder(KdbxFile file, KdbxGroup parent, String name) {
  final problem = checkFolderName(name, parent);
  if (problem != null) throw ArgumentError.value(name, 'name', problem.name);
  return file.createGroup(parent: parent, name: name.trim());
}

/// Renames [folder]. Returns false when the name didn't change.
bool renameFolder(KdbxGroup folder, String name) {
  final n = name.trim();
  if (n == (folder.name.get() ?? '')) return false;
  final parent = folder.parent;
  final problem = parent == null
      ? (n.isEmpty ? FolderNameProblem.empty : null)
      : checkFolderName(n, parent, renaming: folder);
  if (problem != null) throw ArgumentError.value(name, 'name', problem.name);
  folder.name.set(n);
  return true;
}
