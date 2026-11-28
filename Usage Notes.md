# In-progress features

Some features are still being worked on and need a bit of explanation in their current state.

Please direct any questions, suggestions or problems to the Xit project issues page: https://github.com/Uncommon/Xit/issues

## Push and Pull

The push and pull commands currently only push or pull the current branch. Expanded options for those commands will be added in the future.

## Selecting diff lines

Select changed lines by clicking or dragging in the existing line-number gutter.
A click replaces the selection, ⌘-click adds or removes a line, and Shift-click
selects a range. ⌘-drag and ⌘-Shift-click add a range. Ranges can span hunks;
unchanged context and newline annotations are skipped. A gutter drag leaves
keyboard focus on its final selected line. Selected lines have a highlighted
gutter and a subtle outline, with addition/deletion colors retained.

Clicking or selecting text also selects the changed lines it touches. If that
text is wholly within an existing line selection, the line selection stays as it
is, including selected lines elsewhere. Otherwise, it is replaced with the
changed lines touched by the text selection. Native text highlighting and copying
continue to work normally.

Each hunk's buttons switch to **Stage Lines**, **Unstage Lines**, or **Discard
Lines** when that hunk contains selected lines. The count and actions apply only
to that hunk. Hunks without selected lines keep their normal whole-hunk buttons.
**Deselect** clears only its hunk's selection.
After an action, that hunk's selection clears; selections elsewhere survive when
their lines can still be identified reliably after refresh.

The added and deleted sides of a replacement act independently. Staging only the
added side keeps both the old and new text in the index; staging only the deleted
side removes the old text without adding the new text. Select both sides to stage
the replacement. Unstage and discard reverse only the selected edits.

Stage and unstage run immediately. Discard asks for confirmation. If discarding
all added lines would delete an untracked file, the alert names the file and asks
for **Delete File** confirmation. Cancel preserves the file and selection.
Partial staging of new files and partial restoration of deleted files are
supported. Line endings are preserved, with a separator inserted only when needed
to keep inserted content separate from an unterminated line.

With the gutter focused, ↑/↓ moves between changed lines, Shift-↑/↓ selects a
range, Tab moves to/from the action controls, and Escape clears the file's line
selection. Space does not toggle a line. While selecting text, ordinary text
shortcuts such as ⌘A and ⌘C remain available.

If a whitespace filter actually hides changes in a hunk, its header shows
**Hidden whitespace changes**, and line actions for that hunk are unavailable
until those changes are shown. Filtering alone does not disable other hunks.
Fully hidden hunks retain their headers, even when all changes in a file are
hidden.

Line actions support regular UTF-8 text files, including executable files, in
normal staging and amend mode. Binary files, conflicts, symlinks, submodules,
renames/type changes, other encodings, and files requiring unsupported Git content
filters retain their existing file actions. Switching files or staging contexts,
changing whitespace/context settings, and external changes to the displayed diff
clear the line selection.
