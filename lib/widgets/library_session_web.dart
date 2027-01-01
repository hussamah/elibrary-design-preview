import 'dart:js_interop';

@JS('elibraryReadTopHidden')
external bool _read();
@JS('elibrarySaveTopHidden')
external void _save(bool hidden);

bool readLibraryTopHidden() => _read();
void saveLibraryTopHidden(bool hidden) => _save(hidden);
