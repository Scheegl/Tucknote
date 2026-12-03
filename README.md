<p align="center">
  <img src="docs/images/tucknote-icon.png" width="112" height="112" alt="Tucknote app icon">
</p>

<h1 align="center">Tucknote</h1>

<p align="center">Save links, notes, and tasks to a local macOS inbox. Drop a link right where you’re working.</p>

<p align="center">
  <a href="#save-a-link-mid-drag">Quick demo</a> ·
  <a href="#install">Install</a> ·
  <a href="#what-you-can-do">Features</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a> ·
  <a href="#contribute">Contribute</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-8c3159" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon-arm64-8c3159" alt="Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-8c3159" alt="MIT license"></a>
  <a href="https://github.com/Scheegl/tucknote/actions/workflows/check.yml"><img src="https://github.com/Scheegl/tucknote/actions/workflows/check.yml/badge.svg?branch=main" alt="Build and test status"></a>
</p>

## Save a link mid-drag

1. Start dragging a link in your browser.
2. While holding the mouse button, press **⌃⌥Space** (**Control + Option + Space**).
3. Move the link onto **Drop to save in Tucknote** near the pointer and release.

<p align="center">
  <img src="docs/images/drag-capture.png" width="290" alt="Tucknote’s floating drop target reads Drop to save in Tucknote">
</p>

The same shortcut opens quick capture when pressed on its own. Type or paste a link, note, or task, then press **Return** to save. If the shortcut is taken, open **Settings → Capture Shortcut** to choose another. **Settings → Capture Guide** reopens the first-run walkthrough.

You can drag a link or bookmark when the browser exposes its web address. For the current page, try the page icon beside the address if your browser lets you drag it, or copy and paste the address. Tucknote saves the web address right away and fetches the page title in the background when enabled.

<p align="center">
  <img src="docs/images/quick-capture.png" width="420" alt="Tucknote quick capture in dark mode with a link drop area, Keep Open, and a compact list of saved entries">
</p>

## What you can do

- **Review what you saved.** Work through entries one at a time with **Review Inbox**. Complete, archive, or snooze an item until tomorrow, the weekend, or a date you choose.
- **Organize your way.** Create color-coded categories, pin entries, and inspect a link’s title, description, and notes in the details panel.
- **Find anything fast.** Search across Inbox, Completed, and Archive. Click a source tag to filter by site, or press **⌘K** in the main window to jump to a command or entry.
- **Keep links readable.** Tucknote adds site tags and can fetch page titles. It recognizes the same YouTube video across common link formats and points you to the existing entry.
- **Choose your appearance.** The flat interface follows macOS appearance by default. Choose **Light** or **Dark** in Settings.

<p align="center">
  <img src="docs/images/inbox.png" width="960" alt="Tucknote Inbox in light mode with a category sidebar, global search, a saved links list, and a details panel">
</p>

## Install

**Requirements:** macOS 13 or later on an Apple Silicon Mac.

| Option | Status | What to do |
| --- | --- | --- |
| **Ready-to-run app** | Awaiting a notarized build | Once listed under **Assets** on [Releases](https://github.com/Scheegl/tucknote/releases), download the app ZIP, unzip it, and drag `Tucknote.app` into **Applications**. |
| **Source ZIP** | Available now | Click **Code → Download ZIP**, unzip the source, and follow the build steps below. |
| **Git clone** | Available now | Clone the repository using the commands below. This is the easiest path for contributors and for pulling future updates. |

### Build from source

Building requires Apple's **Command Line Tools**. If they are missing, install them with `xcode-select --install`.

For a Git checkout:

```bash
git clone https://github.com/Scheegl/tucknote.git
cd tucknote
./build.sh
open build/Tucknote.app
```

For a source ZIP, open Terminal, change into the extracted folder, then run `./build.sh` and `open build/Tucknote.app`. To keep the app in **Applications**, open `build` in Finder and drag the bundle there. Quit any running copy before replacing it.

### First launch

<img src="docs/images/menubar-mark.png" width="22" height="22" alt="Tucknote pocket mark">

Look for the pocket icon in your Mac's menu bar. Tucknote runs there by design. Right-click the icon for **Open Inbox**, **Settings**, **Refresh Link Titles**, **About Tucknote**, and **Quit Tucknote**.

### Update Tucknote

Right-click the pocket icon, open **About Tucknote**, and click **Check for Updates…**. This free, on-demand check compares your installed version with the latest stable [GitHub Release](https://github.com/Scheegl/tucknote/releases). It works without a GitHub account. The app shows the version and build number in the same window.

- **Installed from source?** When a new source release is available, open it from the update window and download its **Source code (zip)**. Extract it and run `./build.sh`. If you cloned the repo, fetch tags and check out the tag shown on the release page before rebuilding.
- **Installed from an app ZIP?** Open the release downloads and get the new `Tucknote-…-macos-arm64.zip`. Quit Tucknote, unzip the download, and replace `Tucknote.app` in **Applications**. Your inbox is stored separately.

Update checks run only when requested. Tucknote opens the official release page for manual installation.

## Capture from other apps

- **macOS Services:** Select text in a compatible app, then choose **Services → Capture in Tucknote**. If the service is hidden, look under **System Settings → Keyboard → Keyboard Shortcuts → Services**.
- **Shortcuts, browsers, and launchers:** Open a URL like `tucknote://capture?text=Read%20this%20later`. Pass the URL-encoded text as the single `text` parameter. In Shortcuts, encode the text before appending it to `tucknote://capture?text=`, then use **Open URLs**.

Both options stage a draft for review. Press **Add** or **Return** to save it. If you already have a draft, incoming items wait until you save it or clear the input and choose **Show Next**. The queue is temporary and clears when Tucknote quits.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| **Control + Option + Space** | Open quick capture, or reveal the drop target while dragging |
| **Command + V** or **Control + V** | Paste into an input field |
| **Return** in quick capture | Save the draft |
| **Up / Down** | Select a row |
| **Return** on a selected row | Open its editor |
| **Command + Shift + A** | Archive the selected active entry |

## Search and organize

- Press **Command + F** in quick capture to search across sections. Use the scope tabs to narrow results. Select a row with the arrow keys, press **Return** to open its link or edit a note, and use **Command + C** to copy it. Click **Close Search** to return to your draft.
- Use **Pin** from an entry’s menu to keep it above unpinned entries. In the full Inbox, **Uncategorized** shows active items without a category. Click **Select** to categorize, complete, or archive several entries at once. **Undo Archive** restores the previous statuses.
- Click **Paste Link List** in quick capture to preview multiple clipboard URLs together. If a link is already saved, you can open the original or move it back into Inbox.
- Use **Backup → Export Backup** in the full Inbox to save your entries as JSON. **Import Backup** previews how many entries will be added or skipped before merging them into the current library.

## Review and capture

- Select an entry in the main window to see its full title, description, note, category, and actions. Use **Review Inbox** to work through active entries one by one. **Next** skips an entry for the current review.
- Use **Snooze** to move an entry out of the active Inbox until tomorrow, the weekend, or a date you choose. It returns automatically. Use **Snoozed** to bring it back early.
- Use **New Category** in the sidebar to choose a name and a color. Right-click a custom category to reorder it. Backups include custom categories.
- Press **Command + K** in the main window to search for commands or entries. In the main window, drag a link or selected text from your browser to the dashed area under the list.
- In quick capture, click **Keep Open** before switching to your browser, then drag the link to the dashed area. Click **Unpin Window** to restore normal dismissal. Quick capture offers **Undo** after saving one entry and shows a preview for batches.

## Privacy and storage

Entries stay on your Mac in `~/Library/Application Support/Laterfold/inbox.json`. Tucknote retains the original storage path so earlier installs can open the same inbox. Plain-text capture, search, and categories work offline.

YouTube titles are fetched automatically using canonical video or playlist IDs. For other HTTPS sites, Tucknote reads the page title and a short description when available. Hover over a link to see its description. You can turn off automatic fetching in Settings and use **Refresh Link Titles** on demand. Links still open when a page does not expose a title. Read [SECURITY.md](SECURITY.md) for details.

## Contribute

- **Found a bug or have an idea?** [Open an issue](https://github.com/Scheegl/tucknote/issues/new/choose).
- **Want to change the code?** See [CONTRIBUTING.md](CONTRIBUTING.md) for the build checks and pull request process.
- **Found a security issue?** [Report it privately](https://github.com/Scheegl/tucknote/security/advisories/new).
- **Preparing a release?** See the [release guide](Tools/RELEASING.md).

Tucknote is open source under the [MIT License](LICENSE).
