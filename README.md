# E-Library Design Preview

Clickable Flutter web design preview (mockup with sample data) for a personal English e-library and read-along app.

- Library: dark navy wooden shelves with 3D books, floating pill navigation, and filters. The library is the home screen.
- Covers: long-press a book or use its quick sheet to choose an image from your device, select a sample cover, or restore the original cover. Custom images are kept in memory for the session.
- Add book: simulated PDF import with detection of text and scanned PDFs.
- Reader: immersive reflowed Alice in Wonderland (public domain) by Lewis Carroll, landscape illustrations, and real LibriVox audio (https://archive.org/details/alice_wonderland_0711_librivox) with word-by-word highlighting for the opening section. Page-curl turning, page scrubber, go-to-page dialog, white / sepia / black reading themes, highlight colour picker, and font size controls.
- Edit mode: text formatting toolbar (sizes, bold, italic, underline, strikethrough, lists, alignment, indent, highlighter pens, add audio / picture / task).
- Arabic UI by default, with an Arabic / English switch.

## Run

```
flutter pub get
flutter run -d chrome
```

## Web build for GitHub Pages

```
flutter build web --release --base-href /elibrary-design-preview/ --no-web-resources-cdn
```

The release build is also committed in `docs/` so GitHub Pages can serve it from the `main` branch, `/docs` folder.
