---
title: Downloads, uploads and drag and drop
linkTitle: Transfers
weight: 4
---

## Download

- **Drag** files or folders from the window to the Finder or the Desktop.
- Or select them and choose **Download** (⌥⌘S): they go to your **Downloads** folder.
- **Download To…** lets you choose the destination folder.

Folders are downloaded with all their contents.

## Upload

- **Drag** files or folders from the Finder into the window: drop them on a folder to upload them there,
  or on an empty area to upload them to the current folder (in list view, since version 0.60.20, also below
  the last row and between rows).
- Or choose **Upload Files…** (⌘U).

If items with the same name already exist, Finder SSH asks whether to **Replace** them,
**Skip Existing** ones or cancel.

## Moving on the server

Dragging items onto another folder **in the same window** moves them on the server, as in the Finder.
Nothing is downloaded: the move happens on the server and is instant.

## Apps and other packages

Finder SSH recognizes macOS apps (`.app`) and other packages (bundles, Pages or Keynote documents…):
they show their kind, have no disclosure triangle, and can be dragged to the Finder like any file.
Double-clicking one shows its contents, like **Show Package Contents** in the Finder.

## What is preserved

Downloads and uploads copy folders as the Finder would: symbolic links stay links, and permissions
(for example the executable bit of scripts and programs) and modification dates are kept.
That's why a copied app keeps a valid code signature and still opens.
Downloaded folders always stay writable by you, even when they are read-only on the server.

Folders with many files are transferred several files at a time, so even large apps copy quickly.

macOS extended attributes (tags, Finder comments, resource forks) are not carried by SFTP and are not copied.
Uploading an app or package that already exists replaces it entirely.

## Transfers panel

Click **Transfers** in the toolbar to see the progress of downloads and uploads.
Each transfer has buttons to **cancel** it and to **show it in the Finder**; **Clear Completed** tidies up the list.
