# CentMemo App Store listing

For 1.0. Ben, 2026-12-28: "You are taking the screenshots and writing the descriptions,
right? Make sure you use my ben.md voice document to craft any copy you submit." Written
from BEN.md (github.com/bhwilkoff/LearningIsChange), with his own sentences from
docs/WHAT-CENTMEMO-IS.md as the spine, marked "Ben". `tools/asc_listing.py` puts it in
App Store Connect. Every claim has to match the build being submitted.

Facts already set there: support https://centmemo.com/support/, marketing
https://centmemo.com/, privacy https://centmemo.com/privacy/, age rating 4+, category
Finance.

## Subtitle (30 characters max)

Every cent tells a story            <- Ben ("every cent tells a story")

## Promotional text (170 max)

There are far too many charges on my card that go unexamined. So, I made a place to
write the memo for each one, and to read my money back as a story.

## Description

There are far too many charges on my card that go unexamined.            <- Ben

And yet, each purchase was done with intention. It is a marker of something that
happened in your life, and it is a story worth telling if it helps you deepen your
understanding of what you value and what you are "investing" in: experiences with your
kids, great meals that you have had.            <- Ben ("Each purchase made on the apple card was done with intention. ...")

Every cent tells a story.            <- Ben

I want a better way to tell the story of my finances, to myself and to others. So,
CentMemo shows you a purchase you have not written about yet, and you write the memo.
What was it? What did it mean? That is the whole practice.            <- Ben, the first sentence

WHAT YOU CAN DO

- Bring in your purchases, wherever you live. Import a CSV from your bank, or an export
  from Apple Card, Venmo, PayPal, or Cash App. If the file leaves something out,
  CentMemo asks you instead of guessing.
- Connect Apple Wallet on your iPhone for Apple Card, Apple Cash, and Savings, where
  Apple offers them. If you take that access back, CentMemo deletes those purchases and
  the memos you wrote on them.
- Name your own themes, because what you value is yours to name. Then read a month, or a
  theme, as one story.
- Add a photo, a file, or a drawing to a memo. A photo stays in your library unless you
  choose to keep a copy in CentMemo.
- Share a memo as a picture or a link. It never shows the amount, and you can turn a
  link off.
- Write on your iPhone, your iPad, or at centmemo.com. Your purchases and memos are kept
  in your CentMemo account, on our server, so they are there on all of them.

WHAT IT WILL NOT DO

It will not score you. It will not set you a budget. It will not show you an ad, and it
will not sell what you wrote. You can delete your account and everything in it at any
time.

IF YOU USE CLAUDE

You can let your own Claude read your purchases and memos, and help you to understand
your money. But, it can only read. It can never write or change anything, because the
story is yours to tell. It reads Apple Wallet purchases only if you turn that on, and
you can turn it off again. What it reads is sent to Anthropic, the company that makes
Claude, and what it has already read stays in your conversations.

What do your last ten purchases say that you value?

## Keywords (100 characters, comma separated)

memo,spending,journal,card,diary,values,reflection,money story,ledger,purchases,bank,csv

## Screenshots

The real app, never a mockup, with made-up data only: `tools/sim_uitest.py` on GitHub's
Macs, 1320x2868 for iPhone and 2064x2752 for iPad 13-inch, put in
`branding/store-screenshots/` by `tools/local_stack/pictures.sh`. No captions. In order:

1. Unexamined: a purchase waiting for its memo
2. That purchase with its memo and themes
3. Story: the memos read together
4. Narrative: the month
5. That memo as a card to share
6. A bank's CSV being checked, since import is the way in for most of the world
7. Settings, where Claude is connected, with the Apple Wallet choice turned on
