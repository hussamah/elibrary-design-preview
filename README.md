# E-Library Design Preview

Clickable Flutter web design preview (mockup with sample data) for a personal English e-library and read-along app.

- Library: dark navy wooden shelves, floating pill navigation, filters, generated covers, cover picker.
- Reader: reflowed Alice in Wonderland (public domain) with a John Tenniel illustration, a 3-word highlight that follows simulated audio, page-curl turning, white / sepia / black reading themes, highlight colour picker, font size.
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
