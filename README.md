# Passalong, the app

A second-hand market between people, as one Flutter app with the whole shop inside.

[![The film: a chair is bought, handed over and passed along, and its tag gets one more stamp](media/preview.webp)](https://github.com/Khaled-Karam-DEV/passalong-app/raw/main/media/passalong.mp4)

*Press it to download the whole film: 31 seconds with sound, 6 MB. Two phones need a real server. In the demo you play both sides on one phone.*

**[Try the demo in your browser](https://passalong-market.vercel.app)**, with no account. What you do there stays until you reload the page.

![Passalong: used things keep every owner's name. A price tag with four stamps in front of a phone](media/cover.png)

## At a glance

| | |
| --- | --- |
| **The problem** | Two strangers trade. Who goes first, the money or the thing? Here the money waits in the middle until the buyer says "it is right" |
| **What is special** | Every thing keeps a tag with a stamp of each person who owned it |
| **Runs on** | Android phones, and a browser to try it out |
| **Languages** | English and Arabic, light and dark |
| **Built with** | Dart and Flutter |
| **Tested** | Against the answers of the real server, with random crowds, and as a visitor who buys and sells |

It is a demo: the people and things are invented, and no money moves. It needs no server, no account and, on a phone, no internet.

| | | | |
| --- | --- | --- | --- |
| ![First page](docs/first-page.png) | ![An armchair with the stamps of its owners](docs/thing.png) | ![An order that is right: the tag has one more stamp](docs/order.png) | ![An oud on sale, in Arabic, dark](docs/arabic-dark.png) |

## What is in it

- **Buy at the price or say another one.** The seller can take it, say no, or answer with a price of their own.
- **The money waits.** The buyer pays, the seller sends the thing or hands it over, and the seller is paid when the buyer says it is right.
- **Something is wrong?** The buyer says what, with photos. In a real shop the staff would decide. In the demo you do.
- **Pass it along.** The new owner can put the thing up again, and its tag keeps every stamp.
- **Around it:** talks, search with filters, saved things that tell you when the price goes down, reviews and a wallet.

## Try a sale

Press **Try it** on top of the first page and go on as Omar or Nadia. In a talk or an order you change sides with one press, so you play the buyer and the seller.

**Let one day pass** shows what happens by itself: an unpaid order ends after 30 minutes, or after 24 hours if it came from an offer. If the seller does nothing for 5 days, the money goes back. And if the buyer says nothing for 7 days after sending, the seller is paid.

On a phone everything you did is still there after you close the app. In a browser it stays until you reload the page.

## Run it

You need Flutter 3.44.

```sh
flutter run                 # a phone, an emulator or Chrome
dart run tool/check.dart    # every check
flutter build web --release --no-web-resources-cdn
flutter build apk --release
```

## How it is built

| | |
| --- | --- |
| `packages/market/` | The whole shop in plain Dart: rules, money, talks, reviews, search. It knows nothing about Flutter |
| `lib/` | The app: pages, parts and data |
| `lib/demo/` | The demo's own page and tools, and the file it keeps on the phone |
| `test/` | The tests of the app. The shop has its own in `packages/market/test/` |
| `tool/` | One command for all checks, the program that draws the icon, and the build for a web host |
| `film/` | Films the real app for the video, and takes the pictures above |
| `media/`, `docs/` | The film, its preview and cover, and the pictures |

The app talks to the shop through an ordinary http client. In the demo that client answers from memory. Give the app the address of a real Passalong server and it asks that one, with the same pages:

```sh
flutter run --dart-define=PASSALONG_SERVER=https://your-server.example
```

**The money.** Every move is written twice: what leaves one account arrives in another, and a move that does not add up to zero is refused. A balance is always the sum of these lines. Each request of a buyer or seller that moves money carries a key, so asking twice never pays twice.

**The memory.** The demo keeps a list of what was done, not of how things are. When it opens it does everything again, in the same order and with the same clock, and comes out at the same shop. If that list is damaged, the demo begins again and says so.

## How it is tested

- **Against the real server.** Passalong also exists as a full system with a Java server and PostgreSQL. A story of 168 requests was played there and the answers written down. The Dart shop has to give the same answers, line by line.
- **By chance.** Six crowds do 1,500 random things each, and four whole streets do 1,050 each, closed and opened in between. The books must always add up to zero, and a refused request must change nothing.
- **As a visitor.** Whole sales in both languages, on a small screen with double letters, with the app closed and opened in between.

GitHub runs every check and builds the web version and the Android app after each push.

## Good to know

- The payment is not real: one demo card works and one is refused.
- Nobody follows the parcel. The seller types a number.
- The people and things are invented, and their photos are generated.
- The Java server is not in this repo.
- An Android app you build from here is signed with a test key. Android does not install it over a copy with another key, so remove the older one first. What you did in the demo goes with it.
- It was tested on an Android emulator and in Chrome. The browser demo was also tried on a phone, the installed app not yet. There is no iPhone version.

## Letters

IBM Plex Sans Arabic and Kalam (SIL Open Font License), Roboto (Apache License 2.0). The licenses are in `assets/fonts/`.
