import 'dart:js_interop';

@JS('elibraryTiltStart')
external void _start(JSFunction callback);
@JS('elibraryTiltStop')
external void _stop();
@JS('elibraryTiltNeedsPermission')
external bool _needsPermission();
@JS('elibraryTiltWatch')
external void _watch(JSFunction? callback);
@JS('elibraryTiltRequest')
external void _request(JSFunction done);

class TiltSource {
  void watch(void Function()? changed) {
    if (changed == null) {
      _watch(null);
    } else {
      void listener(bool _) => changed();
      _watch(listener.toJS);
    }
  }

  bool get needsPermission => _needsPermission();

  void start(void Function(double x, double y) onData) {
    _start(onData.toJS);
  }

  void stop() => _stop();

  void requestPermission(void Function(bool granted) done) {
    _request(done.toJS);
  }
}
