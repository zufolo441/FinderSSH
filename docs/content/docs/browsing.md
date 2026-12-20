---
title: Browsing files
weight: 3
---

Once connected, the window works like a Finder window.

## Sidebar

- **Home** and **Root** (`/`) of the server you're connected to.
- **Favorites**: folders you've marked on this server. To add the current folder, choose
  **Add to Favorites** from the **Actions** menu (⋯) in the toolbar; to remove one, right-click it in the sidebar.
- **Servers**: your saved connections.
- **Network**: the [SSH servers found on the local network](../network).

## Views

- **As List** (⌘2): sortable columns for name, date, size, kind, permissions and owner.
  Click a column header to sort.
- **As Icons** (⌘1).

In the list, the **disclosure triangle** next to a folder shows its contents without opening it,
as in the Finder. From the keyboard: → expands, ← collapses. ⌥-click the triangle to expand subfolders too
(up to three levels).

## Moving around

| To | Do |
|---|---|
| Open a folder | Double-click it, or ⌘↓ |
| Go to the enclosing folder | ⌘↑ |
| Go back / forward | ⌘[ / ⌘] |
| Go to the home folder | ⇧⌘H |
| Go to a path | **Go › Go to Folder…** (⇧⌘G), e.g. `/var/log` or `~/projects` |
| Show hidden files | ⇧⌘. |
| Reload the folder | ⌘R |

The search field in the toolbar filters the items of the current folder by name.

## Looking at files

- **Double-click a file** to open it with its default app on your Mac.
  The file is downloaded to a temporary copy: changes you make are **not** sent back to the server.
- **Space** (or ⌘Y) opens **Quick Look**.
- **Get Info** (⌘I) shows the inspector with size, permissions, owner and dates.

## Organising

- **New Folder**: ⇧⌘N.
- **Rename**: select one item and choose **Rename…** from the File menu or the context menu.
- **Delete**: ⌘⌫. Deleting is permanent: there's no Trash on the server. Folders are deleted with all their contents.
- **Copy Path**: ⌥⌘C copies the full path of the selected items (or of the current folder).
- **Move**: drag items onto a folder in the same window (see [Transfers](../transfers)).
