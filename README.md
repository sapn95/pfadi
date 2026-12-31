# pfadi

<img src="assets/logo.svg" alt="The pfadi mark: a forward slash next to a text cursor"
     width="112" align="right">

A small macOS file browser with the one thing macOS has never had: an address
bar you can click into and type, with tab completion.

It browses, copies, moves, renames, trashes, unpacks archives and makes
folders, in tabs, with drag and drop, several files at a time, and ⌘Z takes
back any of it. Reveal in Finder from every other application can be pointed at
it.

It is not signed or notarised, which is why the Homebrew formula compiles on
your machine rather than downloading a binary. Finder stays for the two things
macOS will not hand over, and [Instead of Finder](#instead-of-finder) says
exactly which two, why, and what was measured to find out.

```bash
brew install sapn95/tap/pfadi
pfadi-default apply
```

![The pfadi window: a clickable path bar along the top, a filterable sidebar
down the left, and a file list showing each file with the icon of whatever
opens it](assets/screenshots/browsing.png)

Dark by default, an address bar you can click into and type, and every file
showing the icon of the application that opens it.

![A OneDrive folder in pfadi: every subfolder showing a real size, and the
status line reporting 72 files that are online only](assets/screenshots/cloud.png)

A cloud folder. The sizes are measured by walking, so a folder of placeholders
reports what is in it rather than the nothing it occupies on disk, and the
status line counts what has not been downloaded.

## The problem

Finder gives you three ways to see where you are and none to say where you want
to go.

| What it offers | What it does not |
| --- | --- |
| A path bar at the bottom | Read-only. Double-click a segment to jump, but you cannot type in it. |
| A path menu behind ⌘-clicking the window title | A menu of ancestors. No input, no completion. |
| Go to Folder, ⇧⌘G | A modal sheet on top of the window. A detour, not an address bar. |

Every third-party file manager that does have a typable address bar is either
paid ([QSpace], [Path Finder], Commander One), dual-pane by conviction
([Nimble Commander]), or not written for macOS at all.

So: one pane, one path field, keyboard first.

## Keys

```text
⇧⌘G      type a path, with tab completion
click    a folder in the path: everything beside it, with a filter
2×click  a folder in the path: go there
›        the arrow after the last folder: everything inside it
⌘F       filter the folder you are in
         and there is a filter at the top of the sidebar too
space    Quick Look, and again to close it
2×click  open a folder, or hand a file to whatever owns it
return   the same, for whatever is selected
⇧↑ ⇧↓    extend the selection
⌘click   add one row to it, or take one out
⇧click   everything between here and there
a-z      type-ahead: jump to the row whose name starts like that
⌘[ ⌘]    back and forward
⌘↑       enclosing folder
⌘↓       open the selected folder in a tab
⇧⌘H      home
⇧⌘.      hide the dotfiles, which are shown by default
⇧⌘K      the Created column, on and off
⌃⌘A      dark, light, match system
right-click the column headers: which columns to show
drag     a column header to move it
⌘R       refresh
⌘T ⌘N    a new tab, a new window
⌘A       select everything in the list, or all the text in a field
⌘C ⌘V    copy, then paste, with ⌥⌘V to move instead
⇧⌘N      new folder, with the cursor already in its name
⌃⌘N      new file, likewise
F2       rename
⌘⌫       move to the trash, or ask outright where there is no trash
⌥⌘⌫      delete for good, for a share and anywhere else with no trash
⌘Z       undo any of that
⌘I       what is this: kind, size, dates, access, cloud status
⇧⌘C      copy the path of the selection
⌃⌘T      open a terminal here
⇧⌘R      show it in Finder, the real one
⌘D       add this folder to the sidebar, or take it back out
⌘K       connect to a server
⌘E       eject the volume you are looking at, or the one selected
```

## The address bar

The path along the top is clickable, all the way to the root: a path that
quietly begins in the middle is one you have to think about before you can
trust it. Clicking a folder offers everything beside it; the arrow after the
last one offers everything inside it. Both menus have the same shape, with the
filter at the top and already focused, whichever part was clicked and however
few folders are in it. A menu that is sometimes a plain list and sometimes a
searchable one means looking first and reacting second, every single time.

The menu opens the moment you click, and a double click on a folder goes
straight there. Those two are harder to have together than they look: a menu
takes over event tracking the instant it appears, so the second click lands
inside it and nothing can see it coming. Waiting for the system's double-click
interval before opening would show it — and that interval is half a second,
which is far too long for the gesture people actually use. So the double click
is caught on the way out instead: `popUp` blocks until the menu closes, and what
closed it can then be asked.

`⇧⌘G` or the button at the right end of the row swaps the whole thing for a
text field. Tab walks the matches inline, shift-tab goes back, both wrap, and
the status line counts along: `2 of 7`.

Escape does one of two things, and which one depends on whether tab has been
pressed. Part way through walking the matches it puts back exactly what you
typed before the first tab and leaves you in the field. Otherwise it gives up
on the field altogether: the path goes back to where you actually are and the
clickable bar returns.

Return has two jobs, in the order you need them. The first accepts the match
showing and leaves you in the field, so the next tab carries straight on into
the folder you just chose. The second goes there.

A path can be absolute, relative, or start with `~`. Pointing it at a file
hands the file to whichever application owns it.

A path that is not there says so and names it. The field stays open with what you
typed and the cursor at the end, because fixing one letter should not mean typing
the whole path again.

**Return read the field too late.** AppKit ends the edit first and sends the
field's action afterwards, and ending the edit is when pfadi puts the current
folder back into the cell. So by the time the action asked what had been typed,
the answer was where you already were: every typed path navigated to the folder
it started in, which on screen looks exactly like return doing nothing. A share
typed into the same field went the same way and said nothing either. The text is
now taken while the key is still being handled, and `--layout-check` presses
return through the real responder chain.

## The sidebar

**Favourites** are yours: ⌘D adds and removes, a folder dropped between two
becomes one at that position, dragging reorders, and right-click removes. It
starts with Home, Desktop, Documents, Downloads, Applications and the root,
because a file browser that cannot reach `/` is a browser for one folder tree.

**Recents** is the last ten folders, newest first, with home left out: that is
where a window opens when nothing else is known, not somewhere you chose.

**Cloud** and **Locations** are facts about the machine rather than a list
somebody curates, so they cannot be edited. Cloud is whatever is in
`~/Library/CloudStorage` — your OneDrive, Dropbox or Google Drive accounts,
which otherwise live inside a folder macOS hides and are unreachable unless you
already know the path. Locations is the mounted volumes. Both are looked for
again when the window comes forward rather than on every navigation: asking the
kernel for every mounted filesystem blocks on a share whose server has gone
away, and that belongs nowhere near walking a folder tree.

**AirDrop** sits at the top of Locations, where Finder keeps it. Clicking it
opens the system's AirDrop window, which shows who is nearby and whether this
Mac can be seen; that list belongs to macOS and there is no public way to draw
it, so it is opened rather than rebuilt. Files dropped on the row are sent,
and **AirDrop** in the File and right-click menus sends whatever is selected.
It has no shortcut: Finder's is ⇧⌘R, which here is Show in Finder, and a key
that does different things in the two is worse than none.

**Servers** remembers what you have connected to, and always ends in
`Connect to Server…`. A way in that only appears once you already have one is
not a way in. Right-click a row for **Forget This Server**, and while its share
is mounted for **Eject** as well.

**The menu on a row is built for that row.** There was one fixed item,
`Remove from Favourites`, on every row in the sidebar. So a mounted filer had no
way out of the application at all, and a server typed once with a spelling
mistake stayed under Servers for good and beeped when you right-clicked it.

**Eject** is ⌘E, Finder's key for it, and it is in the Go menu under the item
that mounted the thing. It names the volume when the menu opens, takes the window
home first if it is looking at what is going, and is off for the volume the
machine is running from. A share is the case that needs it and the one macOS
describes least helpfully: an SMB mount reports itself as neither ejectable nor
removable, and the only thing that marks it out is that it is not local. A disk
image and a USB stick do say so themselves.

Inside the connect sheet they are a **list** with the same fuzzy filter as
everything else, showing `sapn@filer97.sbb.ch · projects` rather than the whole
address. It was an `NSPopUpButton`: it replaced its own title with whatever was
picked so the label was gone after the first use, dropped the user so a share
you reach as somebody else put you back to guessing, offered no way to remove a
server typed once with a spelling mistake, and could only be reached with the
mouse. Right-click a row to forget it.

## Cloud files

OneDrive, Dropbox, Google Drive and iCloud all leave **placeholder** files: a
name, a size, a date, and no bytes. They look completely ordinary to a
directory listing, which is how copying "everything" quietly pulls a hundred
gigabytes down a metered connection.

A placeholder shows a cloud in the size column, the status line counts them,
and ⌘I says which provider, which account, and how much of the file is actually
on this Mac.

The check is `lstat` against the dataless flag plus the path. **Deliberately
not the File Provider**: asking an extension about an item is how you start
downloading the thing you were only trying to describe. The provider is
resolved once per folder, so a folder outside anybody's cloud costs nothing per
file.

Downloading a placeholder on demand and evicting one to free space are not
here: both need the File Provider domain APIs rather than a filesystem call.
Opening a file downloads it, because that is what the provider does when
something reads it.

## Shares

Type `smb://server/share` or `nfs://filer/export` into the path field and it
mounts and opens. `⌘K` asks instead, with the protocol as a button and the
shape each one expects written under the field.

It understands what people actually paste:

| Pasted | Understood as |
| --- | --- |
| `\\filer\projects` | `smb://filer/projects` |
| `\\filer\team share\docs` | `smb://filer/team%20share/docs` |
| `filer:/export/data` | `nfs://filer/export/data` |

**The path bar and the sheet read the same things.** They did not: the bar
accepted a finished `smb://` address and nothing else, so `\\filer\share`
worked in the sheet, did nothing in the bar, and this table claimed both.

The bar is deliberately stricter than the sheet in one way. In the sheet
`filer/share` is a share, because you are already naming a server; in the bar
the same text is a relative folder, and reading it as a server would take
somebody typing `Sources/PfadiCore` to a machine called Sources. So the bar
takes an address that names its own scheme, and a UNC path — the two forms no
local path can be.

It says when it rewrote something, quoting both back, and a checkbox turns that
off. An already-mounted share is found rather than mounted again, which is how
people end up with `share-1` through `share-4`.

## One match, everywhere

Every filter in pfadi uses the same rule, and it is not `contains`. Somebody
with thirty favourites types the initials of the one they want, and `dwn`
matches nothing at all under a substring search.

The rule is **subsequence**: every character of the query appears in the name,
in order, not necessarily together. What makes that usable rather than merely
permissive is the score — letters next to each other, and letters starting a
word, count for more. So `doc` puts `Dock` and `Documents` above
`undocumented`, which it also matches. Accents and case fold away, so `zurich`
finds `Zürich`.

| Where | Ordering |
| --- | --- |
| The sidebar filter | Best first, within each section |
| The path bar's folder menu | Best first |
| The file list, ⌘F | **Left alone.** This list is in whatever order its sort column says, and reordering it by score would fight the header you just clicked |

The sidebar's filter keeps `Connect to Server…` whatever you type, because a way
in that disappears when you search is not a way in, and it says `No match`
rather than showing you an empty panel.

## Several at once

⇧↑ and ⇧↓ extend the selection, ⌘-click adds and removes one, shift-click takes
everything between. Every action then acts on all of it: copy, move to the
trash, copy the paths, reveal in Finder, drag out, drop in. Quick Look walks
the selection with its own arrows, and the status line counts what is picked
and adds up the file sizes.

Two stay singular on purpose. **Rename** works on one row, because there is one
field editor and one name being typed into it. **Get Info** describes one thing,
because a panel about five files at once is a different panel.

Opening several is the one place it has to choose. One folder is walked into,
because that is what a browser is for; several are opened as tabs, because
there is nowhere else for them to go; files are handed to whatever owns them.

A selection survives a reload. The watcher fires whenever anything in the
folder is written, and losing five picked rows because a build wrote a log file
is the kind of thing that makes a list feel hostile.

## What order the list is in

**Newest first**, for somebody who has never touched it. A folder is opened far
more often to see what has just landed in it than to read it alphabetically,
and the alphabet is one click on the Name header away. Whatever you last
clicked survives a quit.

**Folders are not held above the files.** Every other file browser does that,
and it answers a question nobody asked: sorted by name you want the alphabet,
and a block of folders in front of it means reading the list twice to find a
name you already know. Sorted by date you want what has just changed, and forty
folders on top hide it. So a folder sorts on its own name, its own date, its own
measured size, in among everything else.

## Folder sizes

The size column shows a real number for folders, measured by walking them,
because the filesystem does not record one. Two rules keep that from costing
anything:

- **Only what is on screen.** Scrolling asks for the rows now visible and tells
  the walk in flight to stop if it is no longer one of them.
- **Only once.** Answers are kept, so scrolling back is instant. ⌘R is the one
  thing that throws them away, because re-walking a tree every time the watcher
  fires would make the column cost far more than it is worth.
- **Without rebuilding the row.** A measurement writes into the cell that is
  already on screen. Reloading the row makes new cell views, and a cell replaced
  under the pointer ends the click in progress — in a folder with two dozen
  subfolders the answers arrive in a trickle, and a double click had to be tried
  three times before one landed between two of them. A reload that changes
  nothing now redraws nothing either.

The number is the **logical** size, the same thing the file rows show. It was
the allocated size at first, which is defensible right up until a cloud folder
is measured: a placeholder has no blocks on disk, so a OneDrive folder holding
253 KB across four files read as `Zero KB`. True, useless, and it meant the one
column said two different things depending on which kind of row it was on.

An en dash means not measured yet. `over 4.2 GB` means the walk hit its limit
and the number is a floor rather than a total — a guess dressed as an answer is
worse than an honest bound.

```mermaid
flowchart LR
  columns["the columns on screen"]
  keys["only the resource keys<br/>those columns need"]
  read["read the folder<br/>on a worker thread"]
  order["folders first,<br/>then the sort column"]
  rows["rows drawn"]
  walk["walk the folders<br/>that are visible"]
  kept["kept until ⌘R"]

  columns --> keys --> read --> order --> rows
  rows --> walk --> kept --> rows
```

**Sorting by size sorts the folders too**, which is the reason to measure them
at all. Clicking that header measures every folder in the listing rather than
only the visible ones, because an order worked out from whatever happened to be
on screen is not an order. Rows settle as the answers arrive, and a folder not
measured yet sits at the bottom either way up: unknown is not zero, and
treating it as zero would put it on top of a smallest-first list and then move
it.

## Dark by default

Not "dark if your system is dark" — **dark**. This is a tool for people who
spend the day in a terminal, and a file list is the one window that would
otherwise be a sheet of white in the middle of that.

⌃⌘A cycles dark, light and Match System, and Match System is a third answer
rather than a synonym for light: it hands the decision back to macOS, which is
the only one of the three that follows a schedule.

The appearance is set on the application, not on each window, so panels, menus,
the Open With dialog and every window opened later agree with each other.
Setting it per window is the half-done version that looks worse than not doing
it at all.

## Icons

A file shows the icon of **whatever opens it**, not its document icon. What you
want from a file list is to know what happens when you press return, and macOS's
document icons only sometimes say: a `.sketch` file carries Sketch's branding,
while half of everything else is the same white page.

The trade is real and worth stating: a `.png` and a `.jpg` now look alike,
because they open in the same thing. The **Kind** column is there for when that
difference matters.

Folders keep the icon macOS gives them — no application opens a folder, and on
Tahoe that icon carries the folder's colour and emoji. `~/.Trash` is the one
exception in the other direction: ask LaunchServices for it and you get a blank
document sheet composited over a folder, so pfadi substitutes the wastebasket,
which is what Finder does too.

Which application opens what is cached by extension, because the answer is a
property of the type rather than of the file, and asking is a round trip. ⌘R
forgets it, for when something has just been installed.

## Columns

Twelve of them. Three are on to begin with.

| Column | |
| --- | --- |
| **Name** | Cannot be switched off. |
| **Size** | Files from the filesystem, folders by walking them. |
| **Files** | How many are inside, from that same walk, so it costs nothing extra. |
| **Modified** | |
| **Created** | Blank where the volume records none, which an SMB share often does not. |
| **Added** | When it arrived in this folder. In `~/Downloads` it is the only date that means anything. |
| **Last Opened** | |
| **Kind** | What the system calls it: Folder, PNG image, Terminal script. |
| **Extension** | |
| **Tags** | Finder's, in Finder's order. |
| **Permissions** | `drwxr-xr-x`. Finder cannot show this in a list at all. |
| **Owner** | |

**Right-click the headers** for the list, with a tick against the ones showing.
It is also under **View → Columns**, because a menu you have to know to
right-click for is a menu most people never find. **Drag a header** to move a
column. ⇧⌘K is the shortcut for Created.

Name cannot be hidden, and pfadi says so in the banner rather than greying the
item out with no explanation: a list of sizes and dates with nothing saying
which file they belong to is not a list.

**Only what is on screen is read off the disk.** Tags, owner and permissions
each cost something per entry, and a folder of forty thousand files should not
pay for a column nobody switched on. Switching one on re-reads the folder;
switching one off is a redraw.

Two details that would otherwise bite. **Permissions and Owner come from
`lstat`**, not from the resource keys, because those follow symbolic links and
the interesting thing about a link is the link — a link shows as `l...` here.
And **the column being sorted by is read even when it is hidden**, or a sort
restored from last launch would name a column since switched off and leave the
list in an order with nothing on screen to explain it.

Every header sorts except Files, whose number arrives after the listing does;
sorting by it would put the rows in an order and then change it under the
pointer. Hiding the column being sorted by falls back to name. Widths, order and
the sort all survive a quit.

## Connecting

A mount blocks until the server answers, and an unreachable one takes the whole
TCP timeout — thirty to seventy-five seconds. So connecting is a **state**, not
a message: a spinner in the status bar, the name of what it is connecting to,
and after ten seconds a count of how long it has been waiting.

```text
connecting to filer97.sbb.ch… 23s, no answer yet
```

It said `connecting…` through the ordinary announcement channel before, which
expires after eight seconds so the folder summary can come back. The window
therefore went silent for a minute and then produced an error out of nowhere,
which reads as nothing happening followed by something breaking.

While it is going, nothing else may overwrite it — not a folder that failed to
list, not a watcher firing underneath. And a second connection is refused
rather than started: whichever answered first would stop the spinner for the
one still running, which then looks finished and is not.

Every outcome now says something, including the one that worked:

| | |
| --- | --- |
| `connected to filer97.sbb.ch` | it worked, which used to be silent |
| `filer97.sbb.ch was already mounted` | found rather than mounted again |
| `filer97.sbb.ch wants a name and password` | handed to the system's own dialog |
| the reason it failed | with a beep |

## Passwords for shares

macOS answers first, and for anything Finder has ever connected to that is the
end of it: `NetFSMountURLSync` reads the keychain itself, so a saved share
mounts with no prompt and pfadi does nothing clever.

When the system says it needs credentials, pfadi can ask a command instead of
putting a dialog up:

```bash
pfadi-default credentials \
  'pass-cli item view --vault-name Filers --item-title {host} --field password'

pfadi-default credentials 'op read op://Private/{host}/password'
pfadi-default credentials 'pass show filers/{host}'
pfadi-default credentials off
```

`{host}`, `{share}`, `{user}`, `{scheme}` and `{url}` are filled in.

**[docs/credentials.md](docs/credentials.md)** is the long version: setting up
Proton Pass step by step, the recipes for 1Password, `pass`, Bitwarden and
KeePassXC, when to wrap it in a script, and how to check it against your own
manager.

**Deliberately not "Proton Pass support".** pfadi knows nothing about any
password manager and never will — it runs a command and reads one line. Proton
Pass has an official CLI as of November 2025 and it is the only programmatic
route it offers; 1Password, `pass` and Bitwarden all have one too, and so does
a shell script somebody writes themselves. Naming one of them in the code would
be a dependency on a company. It is the shape `git config credential.helper`
has, for the same reason.

Three things about it are deliberate:

- **It is argv, never a shell line.** A share on a host called
  `filer; rm -rf ~` is a hostname, and with `execve` there is no parser between
  here and the program that could disagree. Quoting is honoured so a vault
  called `"Work Filers"` survives; nothing else is. Anything cleverer belongs
  in a script you point this at.
- **What it prints on stdout is the password and goes nowhere else.** Not into
  the status line, not into an error, not into a log. If the command echoes it
  on stderr too, that line is replaced rather than shown.
- **It is given thirty seconds**, because a password manager may want Touch ID,
  and then killed. The first version read the command's output before waiting,
  which blocks until the command exits — so the timeout was unreachable and a
  command that hung held the mount for as long as it liked. A test found that,
  not a person.

Silence is a normal answer: a manager with no entry for this host has answered,
and the system's own dialog is the right next step rather than an error.

## Writing to disk

Everything that changes anything is reversible. ⌘Z puts back a trashed file,
undoes a rename, trashes a folder that was just created, and unwinds a copy or
a move.

Anything that did not happen gets a **band across the top of the list**, not
just a line in the status bar. The status bar is eleven points of secondary grey
and it is the right place for how many items there are; it is the wrong place
for "that did not happen", which read from where anybody is actually looking as
nothing happening at all. The band stays until it is dismissed or until you go
somewhere else.

**New Folder and New File are in the right-click menu**, not only in the File
menu, because right-clicking the empty part of a folder is how most people ask
for them. Both open with the cursor in the name, because nobody wants a folder
called "untitled folder".

A new file is `untitled.txt` rather than `untitled`: a file with no extension
opens in nothing, and the extension is selected along with the rest of the name
so typing over it costs nothing. A second one is `untitled 2.txt` — the number
goes before the extension, never after it, because "untitled.txt 2" is a name
with a space and a digit inside its extension.

**Some things will not go to the trash, and now they say so.** `~/Documents`,
`~/Desktop`, `~/Library` and the rest of the folders macOS keeps inside a home
directory cannot be trashed — and the refusal is not an error. `trashItem`
returns without throwing, reports where the item supposedly landed, and leaves
the folder exactly where it was. So every trash is checked afterwards rather
than believed, and a selection that mixes the possible with the impossible does
what it can and reports the rest:

```text
moved report.pdf to the trash; could not move Documents:
macOS does not let this folder be moved to the trash
```

**A share has no trash at all, and the system says so before anything is
tried.** Ask macOS where a file on an SMB mount would land if it were trashed
and it answers that the volume has no such place, which is the same refusal
`trashItem` gives a moment later. So the question is asked first. Where the
answer is no, ⌘⌫ opens the only question left — delete it for good? — instead of
attempting a move that cannot work, putting the failure across the window, and
waiting to be asked a second time.

macOS phrases that refusal once per file with the name in front of it, so four
selected files came back as four sentences saying the same thing. The name is
already in the list of what was refused, so it comes off the reason and the four
collapse into one. A selection that mixes a share with somewhere that has a
trash trashes what it can and says what it could not, in one sentence.

A refusal that only turns up while trying still gets the band, and the band
offers the only thing left: **Delete It**, or ⌥⌘⌫ from the keyboard, which is
Finder's own shortcut for it. In a folder OneDrive or iCloud Drive syncs that
removes the file here and the File Provider then removes it on the server, which
is what deleting means there. It asks first, with Cancel as the button return
picks, because nothing can put it back. The folders macOS keeps are never
offered: their refusal is macOS saying no rather than a missing trash, and
answering it by deleting `~/Documents` for good would be the worst thing this
application could do.

⌘Z after a **New Folder** on a share works the same way round. Undoing one still
tries the trash first, because an undo that can itself be undone is the better
one, and where there is no trash it removes the folder it just made. It used to
report that the volume has no trash and leave the folder sitting there.

**⌘Z after a copy or a move takes a folder away only once it is empty.** Not
everything can always go back: the stick the files came from has been pulled
out, or a name is in use again. After a move the file at the far end is then the
only one there is, so it stays, the folder it is in stays with it, and the band
says what stayed and why. It used to remove that folder all the same, which on a
share was for good. When a folder cannot be made again where it came from, the
empty ones at the far end stay too. And what somebody has put into a copied
folder since is not undo's to take, so that folder stays as well.

**A read-only volume has no trash and no delete either.** A mounted disk image,
and a share mounted for reading, report `volumeIsReadOnly` and throw the same
refusal for the trash that a filer does. So the question the missing trash leads
to — delete it for good? — is one that cannot be kept there, and asking it would
be worse than saying nothing. ⌘⌫ says the volume is read only and offers
nothing, and **New Folder**, **New File**, **Rename**, **Unzip** and both pastes
are off rather than offered: a name field that takes a name and then explains
that the volume will not have it is a worse answer than a greyed-out menu item.
A drop is refused while the drag is still in the air for the same reason, asked
about the folder it would land in rather than the one on screen. The two come
apart in both directions: a writable folder can hold a row nothing may be written
into, and `/Volumes` refuses everything itself while the volumes mounted under it
take files. The row under the pointer is asked about once and remembered, since a
drag asks this on every mouse move.

What is asked is whether the folder can be written to, not whether the volume
says it is read only, because the two do not agree and the first one is what
matters. Measured here: `/`, `/Users`, `/System` and `/usr/local` all report
`volumeIsReadOnly` false and all answer `isWritableFile` no. So browsing `/`
greys out New Folder, which is the honest answer — creating one there fails
without `sudo`, and it used to fail after the name had been typed.

The answer is taken once per listing, on the queue the listing is read on. Menu
validation runs every time a menu opens and this question goes to the
filesystem, which on a share means the network.

The reason is kept apart from the other two, because they lead to three
different places: a folder macOS keeps, a volume that cannot be written to at
all, and a folder this user has no permission for. **Delete It** is only offered
where deleting would actually work, which means the folder can still be written
to — unlinking needs the same permission trashing needed, so a file that refused
the trash for want of it would refuse the delete too. It used to be offered
anyway, which asked an irreversible question and then failed at it.

**That message also resized the window.** A label reports the width of its whole
text as the size it wants, and a window may not be smaller than what its content
asks for, so a refusal naming four files asked for 4069 points and the window
became that wide: a strip across the screen with the list squashed into it. The
band now wraps at a width taken from the view it sits in, set before the text
rather than after it, and the status line truncates instead of insisting. Lowering
compression resistance is not enough on its own, because a label still counts
towards `fittingSize`. `--layout-check` measures the window before and after a
long notice.

**Replacing never destroys, where there is a trash.** Choosing Replace during a
paste puts the existing item in the trash first and then copies. A wrong answer
in that dialog is recoverable, which is not true of a file manager that
overwrites in place.

On a share there is nowhere to put it, so Replace removes the old one and the
count at the end says how many went that way. That is not a nicety: `copyfile`
refuses a destination that already exists, and so does `rename(2)`, so leaving
the old file there turned Replace on a filer into "File exists" with nothing
replaced at all.

Which of the two it is gets asked rather than found out by failing. A trash that
is there and refuses one file leaves that file where it is and reports what it
said, because a refusal that may be gone a second later is no reason to destroy
what somebody was replacing.

Replace does not clear a folder to make room for something that is inside it,
nor a file to make room for itself. `foo/foo` taken one level up lands on the
`foo` it is in, and clearing that folder would take the source with it: it is
left alone and the status line says the item cannot replace the folder it is in.
A file pasted onto itself becomes a copy beside it, and so does a second name
for the same file, a hard link. Both are asked of the disk rather than read off
the two paths, which differ as soon as one of them runs through a symbolic link
or was typed in other capitals. Each item is asked about on its own: when two
items are pasted together and the first replaces a folder that the second is
still in, the second goes with that folder.

Copies go through `copyfile` with `COPYFILE_CLONE`. On APFS that is a
constant-time copy sharing blocks until one side is written to, so duplicating
twenty gigabytes costs no time and no disk, and it carries the extended
attributes, ACLs and flags a read-and-write copy silently drops. A move within
one volume is `rename(2)`; across volumes it falls back to copy and delete, and
takes the emptied source folders with it.

The tree is expanded before anything starts, so the progress bar is honest and
Stop lands between two files rather than inside a recursive call. Conflicts are
all resolved up front: being interrupted halfway through a long copy, with no
idea what has already happened, is what makes people stop trusting a file
manager.

Two things it refuses outright: a folder into itself, and a folder into its own
descendant. The containment check compares path components rather than string
prefixes, or `/a/bc` would count as living inside `/a/b`.

## Archives

**Opening a zip unpacks it here and takes you to what came out.** Handing it to
the system opens Archive Utility, which expands it somewhere and tells nobody:
the window still showed the folder as it was, and the result turned up later as
a row somewhere down the list. From a file browser that reads as opening a zip
doing nothing at all.

Return, a double click, or **Unzip** in the File and right-click menus. It
covers what the tools on every Mac can already do:

```text
.zip .jar                                    ditto, which is what Archive
                                             Utility uses, so a Mac zip keeps
                                             its resource forks
.tar .tar.gz .tgz .tar.bz2 .tbz .tar.xz      tar
.txz .tar.zst
```

`.rar` and `.7z` are deliberately absent, and Unzip is not offered for them:
expanding one needs software that may not be installed, and a command that
sometimes does nothing is worse than one that is not there.

Three details that are the whole point of doing it here.

- **An archive holding one folder gives you that folder**, not a folder holding
  a folder of the same name. It is expanded into a staging folder first, and
  what comes out decides what the result is called.
- **Nothing is ever overwritten.** A second unpack of the same archive is
  `payload 2`, the same rule new files and folders follow.
- **The suffix comes off in one piece.** `report.tar.gz` unpacks to `report`,
  because `pathExtension` reads that name as a `gz` and would leave the result
  called `report.tar`.

The name goes to `execve` as an argument and never through a shell, so an
archive called `; rm -rf ~.zip` is a file with a strange name.

**A file that will not open now says so.** `NSWorkspace.open` reports whether it
worked and the answer used to be thrown away, so a file whose type nothing
installed claims gave a window that had visibly done nothing.

## Instead of Finder

```bash
pfadi-default          # what the system has now, changing nothing
pfadi-default apply    # the file viewer, the launcher, the shell function
pfadi-default dock     # the Dock tile, pointed at what is installed now
pfadi-default undo     # all of it back
man pfadi-default      # the long version
```

Every claim it makes is measured at run time rather than assumed, and the
answers are not all the same.

```mermaid
flowchart LR
  apply["pfadi-default apply"]

  viewer["NSFileViewer<br/>global preference"]
  shell["open() in .zshrc"]
  launcher["launcher in ~/Applications"]
  ls["LaunchServices<br/>content types"]

  reveal(["Reveal in Finder,<br/>from any application"])
  terminal(["open . in a terminal"])
  spotlight(["Spotlight finds it"])
  volumes(["Volumes"])
  folders(["Double-click a folder<br/>inside Finder"])

  apply --> viewer --> reveal
  apply --> shell --> terminal
  apply --> launcher --> spotlight
  apply --> ls --> volumes
  ls -. "paramErr -50, every way round" .-> folders

  classDef refused stroke-dasharray: 4 3
  class folders refused
```

**What works, and it is the big one.** `NSFileViewer` is a global preference
that decides what "Finder" means to AppKit. `selectFile:inFileViewerRootedAtPath:`
— the call behind **Reveal in Finder**, **Show in Finder** and **Show in
Enclosing Folder** in every other application — reads it, and hands the file to
whatever it names. Set it, and "show me where this is" from your browser, your
editor or your mail client opens pfadi with the file selected. It has been
undocumented since Mac OS X 10.4 and it is the same mechanism Path Finder and
ForkLift use.

**What does not.** Double-clicking a folder inside Finder.

| | |
| --- | --- |
| Reveal in Finder, from anywhere | **Handed over**, via `NSFileViewer` |
| Volumes | Handed over |
| Folders | **Blocked** |
| Directories | **Blocked** |

Blocked by macOS itself, not by a missing declaration, and asked through the
interface that is current rather than the one that is deprecated:

| Asked how | Answer for `public.folder` |
| --- | --- |
| `NSWorkspace.setDefaultApplication(at:toOpen:)`, macOS 12+ | `NSCocoaErrorDomain 256`, wrapping `NSOSStatusErrorDomain -50` |
| `LSSetDefaultRoleHandlerForContentType`, deprecated | `paramErr` (-50) |
| the same, with `LSHandlerRank: Owner` instead of `Alternate` | `paramErr` (-50) |
| writing the handler into `com.apple.launchservices.secure` | written, then ignored |
| `lsregister -dump` | pfadi **is** a registered claimant, and is refused anyway |

`apply` uses the modern call, because a refusal from a deprecated function is a
weaker claim than a refusal from the current one. It is the same refusal. It
also writes the preference-file entry, reads back what LaunchServices actually
reports, and says so when the two disagree rather than claiming a win.

The command every forum post recommends for this no longer exists:

```console
$ lsregister -kill -r -domain user
The -kill option has been removed because it was dangerous and no longer useful.
```

On a Linux desktop this is one line — `xdg-mime default pfadi.desktop
inode/directory` — which is worth knowing, because it means the wall here is a
decision rather than a missing feature.

Finder cannot be taken out of the Dock either, and not for want of a
preference: it is not in `persistent-apps` at all, because Dock.app draws it.
Removing it means turning off System Integrity Protection and FileVault and
editing the sealed system volume. That is a bad trade for an icon.

Of everything else that claims to replace Finder, only QSpace goes further, and
it does it by **not being Finder's desktop**: it draws its own, so a
double-click on a folder there never reaches Finder in the first place. ForkLift
and Path Finder use `NSFileViewer` and the same preference-file entry, and ask
for a restart that pfadi does not need. That route is in
[Wanted next](#wanted-next), with what it would cost.

So the shell function `apply` installs remains: it sends `open .` and
`open <folder>` to pfadi and leaves `open report.pdf` alone, because it only
takes over when there is exactly one argument and it is a folder.

The launcher it puts in `~/Applications` is a bundle whose only content is the
command that starts pfadi. A symlink there is not indexed, because Spotlight
indexes `~/Applications` but not Homebrew's Cellar. A copy is indexed and then
goes stale the next time brew upgrades the real thing, which is worse: it keeps
launching a version that is no longer installed. A launcher is neither.

`undo` gives everything back, and only what is ours: the launcher goes only if
its bundle identifier says pfadi wrote it, `NSFileViewer` is cleared only if it
still names pfadi, and the shell block is cut out from between its markers so
the rest of the profile survives byte for byte.

The profile is read and written as bytes, so one that is not UTF-8 keeps every
byte. A profile that is a symbolic link stays a link: the block goes into the
file the link points at, which may be a file in a repository of dotfiles, with
the path of this Mac's `pfadi` in it. A profile that cannot be read or written
is left alone and said so, the other steps still happen, and the command ends
with a status above 0.

## Show in Finder

Once pfadi is the system's file viewer, the polite call for this —
`activateFileViewerSelecting` — comes straight back to pfadi. A menu item inside
pfadi that opens pfadi is a command that does nothing and looks like a bug, so
**Show in Finder addresses Finder by name** whenever the system's file viewer is
something other than Finder — pfadi, usually, though the same reasoning holds if
you have pointed it at Path Finder — and uses the polite call when Finder still
has it.

The cost is that the item is not selected, only its folder opened. `open -R`
goes through the same preference and is hijacked too; the only route left that
selects is an Apple Event, which would put a "pfadi wants to control Finder"
permission prompt behind a menu item. Getting to Finder at the right folder is
what somebody asked for. A dialog is not.

## The command

```bash
pfadi                     # the folder the shell is in
pfadi ~/git ~/Downloads   # two folders, as tabs of one window
pfadi -R ./report.pdf     # point at a file rather than opening it
pfadi --help              # and it is pfadi that answers
man pfadi
```

This used to be two lines of shell handing `$1` to `/usr/bin/open`. It was
right about one thing and wrong about the rest: running the binary directly
holds the terminal until the window closes, whereas going through
LaunchServices returns at once and reuses a window that is already open. So
that stayed. What went were `pfadi --help` printing the usage of `open`,
`pfadi a b` opening `a` and dropping `b` without a word, and a missing path
reporting "The file … does not exist" about a folder.

`-R` needs its own flag because a file URL cannot say "select this" — a folder
handed over is one you want opened. So a reveal travels as `pfadi://reveal`
instead, which is also what an incoming Reveal in Finder arrives as.

```mermaid
flowchart TD
  cli["pfadi ~/git"]
  dock["a folder dropped<br/>on the Dock icon"]
  finder["Reveal in Finder,<br/>from another application"]

  parse["Invocation.parse"]
  kind{"what did it mean?"}
  open["open the folder"]
  select["open the folder holding it,<br/>select the file"]
  window["a window, or a tab<br/>of the one in front"]

  cli --> parse --> kind
  dock -- "file URL" --> kind
  finder -- "pfadi://reveal" --> kind
  kind -- "a folder" --> open --> window
  kind -- "a file" --> select --> window
```

## When the one running is not the one installed

`brew upgrade` replaces the bundle on disk and cannot touch a process that is
already running — nothing can. So an application left open across an upgrade
goes on being the old one, silently, and you test the fix you just installed
against the version that had the bug.

That happened six times in one afternoon here, and every time it ended with
somebody saying it still does not work, which was true of what was running.

So pfadi checks when it comes forward, and says so once:

```text
0.33.0 is installed and 0.31.2 is running — quit and reopen
```

Only when the two are different bundles. The same path upgraded underneath it
is not worth mentioning, because quitting and reopening gets the same path
back.

**And the Dock icon used to go with it.** Homebrew installs into a path with the
version in it, so the tile pointed at `…/Cellar/pfadi/0.36.0/Pfadi.app`, and the
next upgrade deleted that folder and left a question mark to be dragged in
again.

Pointing the tile at the stable `…/opt/pfadi/Pfadi.app` symlink instead does not
work, and that was measured rather than assumed: the tile was rewritten to point
there, the Dock restarted, pfadi launched, and the entry read back as the
resolved Cellar path again. The Dock stores where the running bundle actually
is, so there is nothing to aim at that stays still.

So the tile is repaired rather than aimed. pfadi points it at itself whenever it
comes forward and finds it somewhere else, which covers the ordinary case of
upgrading while it is open, and `pfadi-default dock` does it on demand. It only
ever **repairs**: an application that adds itself to your Dock because you
happened to start it is doing something it was not asked to do.

`pfadi --version` prints which bundle it would open, for the other half of the
same problem: the command and the application are installed together and can
still end up apart.

```bash
$ pfadi --version
pfadi 0.33.0
opens /opt/homebrew/Cellar/pfadi/0.33.0/Pfadi.app (0.33.0)
```

**And printing it was not enough.** Here on 0.41.0 it said `pfadi 0.41.0` and
`opens …/git/pfadi/build/Pfadi.app (0.40.0)`, from any folder and with no
`PFADI_APP` set, while Homebrew had upgraded both halves. LaunchServices is asked
first so that an application moved somewhere of its own is still found, and it
answers with the bundle it saw registered last, which on a machine that also
builds from source is the copy in `build/`.

So the answer is checked rather than taken: a command knows which version it is,
and out of everything found — LaunchServices first, then Homebrew, `/Applications`,
`~/Applications` and `build/` — the bundle whose version matches is the one
opened. Nothing matching still opens the first one found, because an old window
is a better answer than no window. `pfadi-default apply` picks the same way,
where getting it wrong would point the whole system at the stale copy.

## Build

Needs Swift 6 and macOS 14. The Command Line Tools are enough; Xcode is not
required, which is the whole reason the test target looks the way it does.

```bash
PFADI_CHECK_FOLDER=~/somewhere \
  swift run pfadi --layout-check # …and against a folder of your own
swift build                     # the binary
swift run pfadi-selftest        # the tests
swift run pfadi --layout-check  # the window, clicked through
./scripts/coverage.sh           # how much of PfadiCore that ran, with a floor
./scripts/check-diagrams.sh     # every diagram in this README still renders
./scripts/check-icon.sh         # the committed icon is what the code draws
./scripts/make-app.sh           # build/Pfadi.app
```

`PFADI_CHECK_FOLDER` runs the opening and listing checks against a folder you
name, which is how a tree that behaves differently — a cloud mount, a
network share — gets looked at without inventing one a CI runner cannot have.
Point it at something with a folder inside it; with nothing to open, that part
says so and is skipped rather than reported as a defect.

The icon is the other way round: `assets/Icon.icns` is committed, and
`scripts/make-icon.swift` draws it. It used to be rendered at every build,
which kept it in step with the palette it came from and also put AppKit and
`iconutil` in the install path. That is where it broke: under Homebrew's build
environment `iconutil` called the iconset invalid, the same script having
produced it correctly everywhere else, and 0.39.0 could not be installed at
all. An install has no business rendering images. `check-icon.sh` regenerates
the file and compares it byte for byte, so the committed one cannot drift from
the code that draws it; the renderer is deterministic, which is what makes that
a check rather than a coin toss.

The diagrams above are ```` ```mermaid ```` blocks rather than committed SVGs,
because GitHub renders them itself and a second copy of a picture is a second
copy to keep in step. What a committed SVG would have proved — that the source
parses — `check-diagrams.sh` proves instead, by handing every block to the real
renderer and throwing the output away.

Coverage is measured on PfadiCore and CI fails below 80%. Not on the AppKit
half: that is what `--layout-check` is for, and a single number covering both
would hide whichever one was slipping. `swift test --enable-code-coverage`
cannot be used because the tests are a plain executable, so the instrumentation
is asked for directly and the profile merged by hand, which is all `swift test`
does anyway.

There is no Developer ID signature and no notarisation, and that is a decision
rather than an omission. A certificate needs an Apple Developer Program
membership at 99 USD a year and there is no free route to one. What it would
buy is handing somebody a prebuilt `.app` that opens on a double click, and
nothing else: the formula compiles on the machine it will run on, and a locally
built binary is never quarantined. `scripts/sign-and-notarise.sh` and the
`sign` job stay, and turn a certificate into a signed release the day one
exists.

Releases are cut by tagging. `VERSION` is the single source of truth and the
release workflow refuses a tag that disagrees with it.

It can also be run for a tag that already exists, from the Actions tab. A tag
push is a webhook, and GitHub throttles webhooks when Actions is having a bad
day: on 6 August 2026 a pushed tag produced no run at all and three releases
had to be cut by hand. One trigger is not enough for the one workflow that has
to happen.

## How it is put together

| Path | What lives there |
| --- | --- |
| `Sources/PfadiCore` | Listing, sorting, completion, type-ahead, the watcher, transfers, favourites, preferences, shares. No AppKit, so it can be tested. |
| `Sources/pfadi` | The window, the list, the path bar, the sidebar, the menus. AppKit, built in code, no nib files. |
| `Sources/pfadi-cli` | The `pfadi` command. Parses the arguments, then hands them to LaunchServices. |
| `scripts/coverage.sh` | Coverage on PfadiCore, with the floor CI enforces. |
| `Sources/pfadi-default` | The tool that puts pfadi where Finder is. |
| `man/` | The manual pages, checked against `--help` by the tests. |
| `Tests/PfadiSelfTest` | The tests, as a plain executable. |
| `scripts/` | The `.app` bundle, the icon, signing. |
| `Formula/pfadi.rb` | The Homebrew formula, copied into the tap on release. |

Four decisions a reader trips over.

**The tests are an executable, not a `.testTarget`.** XCTest and swift-testing
both ship inside the full Xcode install, so `swift test` cannot run on a machine
with only the Command Line Tools. A 15 GB download is a steep price for three
hundred assertions.

**There is a window check.** A layout mistake is invisible to a build, to the
tests and to a launch: the application starts, and the window is sixty points
tall with the filter off the edge. `--layout-check` builds the real window
off-screen at two sizes, measures every control, and fails on an **ambiguous**
layout, because a view free to be in two places will eventually pick the wrong
one.

It then clicks through it. The root was unreachable for three versions while
the model that knew about it was correct the whole time, so reading the model
proved nothing. These go through the same code a click runs: the path bar's own
button action, the sidebar's own selection handler. They also wait for the
listing, because reading a folder happens on a worker and arrives on the main
queue, and a check with no run loop turning sees an empty folder every time.

Keys go through the responder chain for the same reason. Typing a path and
pressing return is what this application is for, and nothing checked it, because
the commit was private and no check could reach it. It was broken for every path
there is. A check that called the action directly would have passed the whole
time, because what was wrong sat between the key and the action, so the check
writes into the field editor and sends `insertNewline:` through it.

**The path bar is buttons, not `NSPathControl`.** That control reports the same
intrinsic width whatever it shows, sixty points for one folder or for ten, so
nothing beside it can be placed relative to its contents and the whole row ends
up underdetermined.

**Directory URLs go through one funnel.** Foundation appends a trailing slash
when it has consulted the filesystem and none when it has not, so the same
folder produces two URLs that compare unequal. `PathCompletion.directoryURL` is
the single spelling, and it took three separate bugs to learn that.

## CI

Every pull request runs, on the newest published version of each action:

| Job | What it proves |
| --- | --- |
| build and self-test | `swift build`, the suite, the layout check, and that `make-app.sh` produces a launchable bundle |
| swift-format | `swift format lint --strict` |
| lint workflows | actionlint, yamllint, markdownlint |
| secret scan | gitleaks over the full history |

The build job runs on macOS because AppKit does not cross-compile, and so does
the format job, because `swift format` comes with the toolchain rather than from
a package. The other two run on Linux, because they do not need anything else.

## Wanted next

- **Expandable folders in the list**, the way an open panel does it.
- **Renaming several at once**, which needs a dialog rather than a field editor.
- **Its own desktop**, which is the only remaining way to make a double-click on
  a folder land here. It means `CreateDesktop false` and taking over icon
  layout, drag and drop, the context menu and Stacks, and it would still only
  cover the desktop. QSpace is the one competitor that does it.
- **Downloading and evicting cloud placeholders**, which needs the File
  Provider domain APIs.

## Licence

MIT, see [LICENSE](LICENSE).

[QSpace]: https://qspace.awehunt.com
[Path Finder]: https://cocoatech.io
[Nimble Commander]: https://magnumbytes.com
