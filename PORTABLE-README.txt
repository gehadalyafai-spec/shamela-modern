Shamela Studio 0.90.0 — independent, unofficial Windows interface.
This portable build contains the application runtime, not the original Shamela books or databases.
Requires a separately installed compatible Shamela library (Lucene 10.4.0 and its bundled Java).
Keep the executable, DLLs and data directory together. Run shamela_modern.exe or Launch-Studio.cmd.
For an alternate library location, run Launch-Studio.cmd "E:\shamela" from a terminal.
The default library folder is the path used when building the release (normally D:\shamela).
Personal research data remains in the separate local application profile. Moving the app does not remove the profile.
This is an unsigned portable release candidate; verify it locally before sharing, and do not distribute the original library with it.

Optional per-user installation: run Install-Studio.cmd (or Install-Studio.cmd "E:\shamela"). It asks before copying, refuses an existing version folder, and creates a versioned Start Menu shortcut without administrator privileges. If installation fails, inspect the new folder; no existing version is overwritten.
To remove this version, close the app, remove only its 0.90.0 folder under %LOCALAPPDATA%\Programs\ShamelaStudio and its versioned Start Menu shortcut. Do not remove the separate ShamelaModern profile or original library folder.

Before moving or upgrading your personal data, use the command palette (Ctrl+K) and the complete profile backup. The .db snapshot includes local PDF links and preferences, not the PDF files. It is not encrypted. For manual full recovery: close all instances of Studio, preserve the current profile DB and any sidecar files in a separate folder, verify the backup belongs to the same library root, then copy the snapshot to the exact profile filename shown in the backup dialog. Reopen and check your data. JSON merge is safer for combining research from multiple profiles. Never replace the original library databases.
