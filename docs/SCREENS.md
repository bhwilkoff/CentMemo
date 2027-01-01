# What each screen is for

One section for each screen, written before the screen is built or changed: who uses each thing, what
they came to do, and how often (`docs/AGENT-RULES.md`, Design; the columns are explained in
`docs/templates/SCREENS-template.md`). Started 2026-12-28 with the review before the first submission.

## Signed out

Files: apple/iOS/Views/SignInView.swift, index.html, css/styles.css
Views: SignInView
From: open
For: start keeping memos on what they spend

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Sign in with Apple | someone new, or back on a new device | get to their own purchases | rarely | |
| Privacy, and Terms | someone deciding whether to trust it | know what happens to their data | rarely | |

## Unexamined

Files: apple/iOS/Views/LedgerViews.swift, apple/iOS/Components/EntryRow.swift, apple/iOS/Components/SuggestionCard.swift, js/app.js, index.html, css/styles.css, apple/App/CentMemoApp.swift, apple/macOS/ContentView_macOS.swift, tools/shots_web.js
Views: UnexaminedView, ContentView_macOS
From: open
For: write about one purchase they have not thought about yet

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The suggestion | someone with a minute | remember one purchase without choosing which | most visits | |
| The purchases | someone with one in mind | write about that one | many visits | |
| Another suggestion | someone the first one says nothing to | be asked about something else | some visits | |

## Purchase

Files: apple/iOS/Views/EntryDetailView.swift, js/app.js, css/styles.css, index.html
Views: EntryDetailView
From: Unexamined > an item
For: write what a purchase was and what it meant

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The memo | anyone here | say what this was | most visits | |
| Themes | someone who sees a pattern | put it with others like it, right under the memo | many visits | |
| Every visit | someone who goes there often | see the other times | some visits | |
| Draw, Add a photo, and Add a file | someone with more than words | keep a picture or a receipt with it | some visits | |
| Share | someone with a person in mind | show one memo to them | rarely | |
| The amount and the bank's facts | someone checking | see what the bank said | rarely | |

## Drawing

Files: apple/iOS/Components/InkViews.swift
Views: InkSheet
From: Unexamined > an item > Draw or write
For: add a drawing or handwriting to one memo

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The page | someone with more than words | draw or write on it | most visits | |
| Done, and Cancel | the same | keep it, or not | most visits | |
| Add as words | the same | have their handwriting typed into the memo | some visits | |

## Setting

Files: apple/iOS/Views/SettingPageView.swift, apple/iOS/Views/PlaceViews.swift, index.html, css/styles.css, js/app.js
Views: SettingPageView
From: Unexamined > an item > Every visit
For: see everything they wrote about one place

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The visits | someone who goes there often | read what they wrote each time | most visits | |
| Is this the place | someone on a first visit here | have the right address kept | rarely | |
| Rename | someone whose bank writes odd names | call it what they call it | rarely | |

## Narrative

Files: apple/iOS/Views/LedgerViews.swift, apple/iOS/Components/EntryRow.swift, apple/iOS/Components/ThreadRow.swift, js/app.js, index.html, css/styles.css
Views: LedgerView
From: Narrative
For: read a month of their money in order

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The month's purchases and memos | someone looking back | see what happened that month | most visits | |
| The month arrows | someone with another month in mind | go to a different month | many visits | |
| Spent, Paid or credited, and Memos | someone who wants the size of it | know how much, and how much is still unwritten | many visits | |
| By category | someone comparing | see where more went than last month | some visits | |
| Filter | someone after one kind | see only some of the month | rarely | |

## Story

Files: apple/iOS/Views/StoryViews.swift, js/app.js, index.html, css/styles.css
Views: StoryView
From: Story
For: read their memos together, as a story

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The memos | someone reading back | read what they wrote | most visits | |
| Themes | someone thinking of one part of life | read only what belongs to it | many visits | |
| Month | someone after another time | read a different month, or all of it | some visits | |

## Share

Files: apple/iOS/Components/ShareMemo.swift, apple/iOS/Components/MakeLink.swift, apple/iOS/Components/OneShare.swift, js/app.js, css/styles.css
Views: ShareMemoSheet, MakeLinkSheet
From: Unexamined > an item > Share
For: send one memo to somebody

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Share | someone with a person in mind | send it | most visits | |
| Picture, and Link | the same | choose what the other person gets | many visits | |
| Mark the words that matter | someone who cares how it looks | make a few words stand out | some visits | |
| The card | someone about to send it | see what the other person will get, while choosing | most visits | |
| Look, Color, and Shape | someone who cares how it looks | make it theirs before it goes | some visits | |

## Share a theme

Files: apple/iOS/Views/StoryViews.swift, apple/iOS/Components/ShareTheme.swift, apple/iOS/Components/ShareMemo.swift, apple/iOS/Components/OneShare.swift, js/app.js, index.html, css/styles.css
Views: ShareThemeSheet
From: Story > an item > Share this theme
For: send the memos of one theme to somebody

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Share | someone with a person in mind | send it | most visits | |
| Picture, and Link | the same | choose what the other person gets | many visits | |
| The card | someone about to send it | see what the other person will get, while choosing | most visits | |
| Look, Color, and Shape | someone who cares how it looks | make it theirs before it goes | some visits | |

## Settings

Files: apple/iOS/Views/SettingsView.swift, js/app.js, index.html, css/styles.css
Views: SettingsView
From: Settings
For: change what CentMemo uses, brings in, and shares

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Bring in purchases | someone with a new month | get their latest purchases in | many visits | |
| Color | someone making it theirs | change how it looks | some visits | |
| Themes, and Starter themes (closed until opened once a theme is held) | someone whose values changed | change the names they sort by | some visits | |
| Your links | someone who shared | stop a page they shared from being seen | rarely | |
| Connect Claude | someone who uses Claude | let their assistant read their memos | rarely | |
| Account | someone leaving, or on a shared device | sign out or delete everything | rarely | |

## Settings, signed out

Files: apple/iOS/Views/SettingsView.swift
Views: SignedOutSettings
From: Settings
For: read the policies, or get help, before signing in

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| Support | someone who can't get in | ask for help | many visits | |
| Privacy, and Terms | someone deciding whether to trust it | learn what happens to their purchases | some visits | |

## Check this file

Files: apple/iOS/Views/ImportCheckView.swift, js/app.js, index.html, css/styles.css, apple/Shots/Gallery.swift
Views: ImportCheckView
From: Settings > Import a CSV > an item
For: make sure a bank's file is read the right way

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The questions | someone whose bank's file leaves something out | say what the file does not | most visits | |
| The file's own purchases | the same | see that they are read right | most visits | |
| Import | the same | bring them in | most visits | |

## A shared memo

Files: s/index.html, js/money/story-page.js, css/story-page.css, css/styles.css
Views: page s
From: open
For: read a memo someone sent

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The memo | a friend or relative with the link | read what they wrote | most visits | |
| CentMemo | someone whose link no longer works, or who wonders what this is | find out where this came from | some visits | |

## Cast receiver

Files: cast/index.html, css/styles.css
Views: page cast
From: open
For: nothing yet: the scaffold of a platform ruled out (AUTONOMOUS_PROGRESS, tick 5)

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The name | someone who came to this address | know whose page it is | rarely | |

## Policies and help

Files: privacy/index.html, support/index.html, terms/index.html, css/styles.css, press/_press.json, press/index.html
Views: page privacy, page support, page terms
From: open
For: read what happens to their data, how to bring purchases in, and the terms

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The page's words | someone deciding whether to trust it, or stuck | find the answer they came for | most visits | |
| CentMemo | someone who came from a link | get to the app | some visits | |

## Connect Claude

Files: connect/index.html, css/styles.css
Views: page connect
From: open
For: let their assistant read their memos

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The steps | someone who uses Claude | add CentMemo to it | most visits | |
| What Claude can read | someone deciding | know what it will see | many visits | |
| CentMemo | someone who came from a link | get to the app | some visits | |

## Approve Claude

Files: oauth/consent/index.html, js/consent.js, css/styles.css
Views: page oauth/consent
From: open
For: allow or refuse Claude's request to read their memos

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The message, or the request | someone connecting Claude | see what is being asked and answer it | most visits | |
| Connect Claude | someone who opened it with nothing to answer | learn how to connect | rarely | |
| Privacy | someone deciding | know what happens to their data | rarely | |

## Brand

Files: brand/index.html, css/styles.css
Views: page brand
From: open
For: see the mark, colors, and type

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The mark, and the colors | someone writing about CentMemo, or making something for it | use them as they are | most visits | |
| CentMemo | someone who came from a link | get to the app | some visits | |

## Where to get a CSV

Files: apple/iOS/Views/SettingsView.swift, apple/Shots/Gallery.swift
Views: ExportPathsSheet, ExportPathRows
From: Unexamined, before anything is brought in
For: find the button in their bank that gives them a file to bring in

| Element | Who | Came to | How often | Owner |
| --- | --- | --- | --- | --- |
| The steps for each place | someone with no file yet | have their own purchases show up here | most visits | |
| Choose a file | someone who has saved the file | bring it in | most visits | |
| Done | the same | go back without bringing one in | some visits | |

The item is the Where to get a CSV button, on Unexamined while there are no purchases yet. Its name is
five words, one more than the From line takes.
