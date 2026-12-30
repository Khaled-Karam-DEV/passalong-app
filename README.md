# Passalong, the app

A second-hand market between people, as one Flutter app with the whole shop inside. Buy something, hold the money, hand it over, pay the seller, pass the thing along. No server, no account and no net are needed.

It is a demo: the people and things are invented, and no money moves.

| | | | |
| --- | --- | --- | --- |
| ![First page](docs/first-page.png) | ![An armchair with the stamps of its owners](docs/thing.png) | ![An order that is paid](docs/order.png) | ![First page in Arabic, dark](docs/arabic-dark.png) |

## At a glance

| | |
| --- | --- |
| **The problem** | Two strangers trade. Who goes first, the money or the thing? Here the money waits in the middle until the buyer says "it is right" |
| **What is special** | Every thing keeps a tag with a stamp of each person who owned it |
| **Runs on** | Android and every modern browser, from the same code |
| **Languages** | English and Arabic, light and dark |
| **Built with** | Dart and Flutter, nothing else |

## Try a sale

Press **Try it** on top of the first page and go on as Omar or Nadia. In a talk or an order you can change sides with one press, so you play the buyer and the seller. Two phones hear of each other only with a real server: the demo is a shop of its own on each phone. **Let one day pass** shows what happens by itself: an unpaid order ends after 30 minutes, an order that nobody sends ends after 5 days and the money goes back, and 7 days after sending the seller is paid.

On a phone everything you did is still there after you close the app. In a browser it stays until you reload the page.

## How it is built

| | |
| --- | --- |
| `packages/market/` | The whole shop in plain Dart: rules, money, talks, reviews, search. It knows nothing about Flutter |
| `lib/` | The app: pages, parts and data |
| `lib/demo/` | The demo's own page and tools, and the file it keeps on the phone |
| `tool/` | One command for all checks, and the program that draws the icon |

The app talks to the shop through an ordinary http client. In the demo that client answers from memory. Give the app the address of a real Passalong server and it asks that one, with not one page changed:

```sh
flutter run --dart-define=PASSALONG_SERVER=https://your-server.example
```

**The money.** Every move is written twice, what leaves one account arrives in another, and a move that does not add up to zero is refused. A balance is always the sum of these lines. Each request that changes something carries a key, so asking twice never pays twice.

**The memory.** The app keeps a list of what was done, not of how things are. When it opens it does everything again, in the same order and with the same clock, and comes out at the same shop.

## Run it

You need Flutter 3.44.

```sh
flutter run                 # a phone, an emulator or Chrome
dart run tool/check.dart    # every check
flutter build web --release --no-web-resources-cdn
flutter build apk --release
```

## How it is tested

- **Against the real server.** Passalong also exists as a full system with a Java server and PostgreSQL. A story of 168 requests was played there and the answers written down. The Dart shop has to give the same answers, line by line.
- **By chance.** Six crowds do 1,500 random things each, and four whole streets do 1,050 each, closed and opened in between. The books must always add up to zero, and a refused request must change nothing.
- **As a visitor.** Whole sales in both languages, on a small screen with double letters, with the app closed and opened in between.

## What is not real

- The payment: one demo card that works and one that is refused.
- The parcel: the seller types a number, nobody follows it.
- The people, the things and their photos: invented, the photos are generated.
- The Android build is signed with a test key, so it is not ready for a store.
- There is no iPhone version yet.

## Letters

IBM Plex Sans Arabic and Kalam (SIL Open Font License), Roboto (Apache License 2.0). The licenses are in `assets/fonts/`.
