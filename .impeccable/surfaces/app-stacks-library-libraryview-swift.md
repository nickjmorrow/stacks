---
version: 1
slug: "app-stacks-library-libraryview-swift"
primary_target: "app/Stacks/Library/LibraryView.swift"
related_targets: []
---

## Scope
The library screen (regular width: Mac window and iPad). Mode: operate. Job: browse the shelves and pick the next book; tidying is secondary and keeps a list view.

## Direction contract
Seed: c41391bf (surface, operate). Chosen: cover wall.

THESIS: The library is a wall of the owner's covers. The books are the interface; text appears only where the eye lands.

FIRST VIEWPORT: Current reads open the wall at a larger size with title, author and progress beside them, then Want to read, Read and Gave up as dense bands of 2:3 covers with no captions. Each band has a serif heading and a quiet count.

VISITOR PATH: Scan the covers, hover one to read it, click to open its page. Filter by status or tag group, or search, from the toolbar row. Switch to List for tidying.

SIGNATURE INTERACTION: When the pointer lands on a cover, it lifts and a caption plate rises inside it with title and author, while the rest of that band dims. Reduce Motion: no lift, just the caption.

REACH: Night palette, Literata for titles, SF for everything else; generated covers get warm hues per title so missing covers don't flatten the wall. Phone keeps its list.

RISK: Without captions, look-alike covers are hard to tell apart. Hover and search carry that; the List view stays one click away.
