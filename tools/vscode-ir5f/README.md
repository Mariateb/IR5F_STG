# IR5F scripts in VS Code

Colors `.ir5f` files, says what a word means when the mouse is over it, closes
brackets, and comments lines with Ctrl+/.

To install it, copy this folder into VS Code's extensions folder, then restart
VS Code:

- Windows: `%USERPROFILE%\.vscode\extensions\ir5f`
- macOS and Linux: `~/.vscode/extensions/ir5f`

`syntaxes/ir5f.tmLanguage.json` and `docs.json` are written by
`tools/write_syntax.gd`: change the scripts in `tools/`, not the files.
