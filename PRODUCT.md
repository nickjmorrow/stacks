# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

(One SwiftUI app on iPhone and iPad, and on the Mac through Mac Catalyst. The Mac window is a first-class target, not a stretched iPad screen.)

## Users

One owner: a reader with a few hundred EPUB and PDF files of their own. They use Stacks on a phone, a tablet and a laptop, mostly in the evening and at night.

## Product Purpose

Stacks replaces Apple Books for books the owner has as files. It keeps the library organized (status, tags in groups, who recommended it, rating, private notes), fills in looked-up details (author, year, genre, a one-line summary), and gives a reader that feels good on every device, with the reading position kept in step between them.

Success: the owner opens Stacks rather than Apple Books, and on the Mac uses it to browse their shelves and pick what to read next.

## Positioning

A private library built from the owner's own files and opinions: one self-hosted catalog shared by every device, with highlights, notes, sessions and positions owned by the owner, not by a store.

## Operating Context

- The library on the Mac is mainly for browsing and picking the next book: covers lead, the current reads are close at hand, and filtering by status and tag group is quick. Tidying (tags, ratings, details) happens too but is secondary.
- Reading happens mostly at night, which is why the library is always on the warm, low-blue Night palette; the reader has its own theme setting (Night, Midnight Sun, Paper).
- Book data comes from a server on the owner's private network; the apps work offline from downloaded files.
- Book statuses: want, reading, done, gave up.

## Capabilities and Constraints

- Native SwiftUI with Readium for paged and PDF reading, plus Stacks' own continuous-scroll EPUB view.
- Covers come from the server; a book without one gets a generated cover drawn from its title.
- A home-screen widget on iPhone and iPad (not on the Mac).
- DRM-locked store purchases are out of scope and never appear.
- No buying, sharing, social features or audiobooks.

## Brand Commitments

- The library uses the Night palette (warm brown-blacks, parchment text, amber accent). Approved by the owner; keep it.
- Literata is the bundled reading serif; Atkinson Hyperlegible is bundled for readability.
- App icon: a white open book on an amber-to-scarlet tile.

## Evidence on Hand

- A real library of about 330 books with covers, statuses, tags and ratings, available through the running server.
- No screenshots, testimonials or marketing material exist, and none are needed.

## Product Principles

1. The books are the interface: covers and titles carry the screen, controls stay quiet.
2. Feel like an app made for each device: a Mac window behaves like a Mac app, a phone like a phone.
3. Night first: comfortable to look at in a dark room.
4. The owner's own data stays the owner's: nothing leaves their server.
