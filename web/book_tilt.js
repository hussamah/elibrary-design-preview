(function () {
  var active = false;
  var callback = null;
  var lastOrientation = 0;
  var granted = false;
  var received = false;
  var touched = false;
  var missing = false;
  var dismissed = false;
  var timer = null;
  var watcher = null;

  function notify() {
    if (watcher) watcher(window.elibraryTiltNeedsPermission());
  }

  function clearCheck() {
    if (timer !== null) clearTimeout(timer);
    timer = null;
  }

  function scheduleCheck() {
    clearCheck();
    if (!touched || !callback || received || dismissed || document.hidden) return;
    timer = setTimeout(function () {
      timer = null;
      if (callback && !received && !dismissed && !document.hidden) {
        missing = true;
        notify();
      }
    }, 2000);
  }

  function firstTouch(e) {
    if (e.type === 'pointerdown' && e.pointerType === 'mouse') return;
    if (touched) return;
    touched = true;
    scheduleCheck();
  }
  window.addEventListener('touchstart', firstTouch, {passive: true, capture: true});
  window.addEventListener('pointerdown', firstTouch, {passive: true, capture: true});
  var ua = navigator.userAgent || '';
  var ios = /iPad|iPhone|iPod/.test(ua) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

  function emit(x, y) {
    if (!active || !callback || !isFinite(x) || !isFinite(y)) return;
    if (!received) {
      received = true;
      missing = false;
      clearCheck();
      notify();
    }
    var angle = 0;
    if (screen.orientation && typeof screen.orientation.angle === 'number') {
      angle = screen.orientation.angle;
    } else if (typeof window.orientation === 'number') {
      angle = window.orientation;
    }
    var r = angle * Math.PI / 180;
    callback(x * Math.cos(r) + y * Math.sin(r),
             -x * Math.sin(r) + y * Math.cos(r));
  }

  function orientation(e) {
    if (e.beta == null || e.gamma == null) return;
    lastOrientation = Date.now();
    emit(e.gamma, e.beta);
  }

  function absoluteOrientation(e) {
    if (Date.now() - lastOrientation < 1500) return;
    if (e.beta == null || e.gamma == null) return;
    emit(e.gamma, e.beta);
  }

  function motion(e) {
    if (Date.now() - lastOrientation < 1500) return;
    var a = e.accelerationIncludingGravity;
    if (!a || a.x == null || a.y == null || a.z == null) return;
    var magnitude = Math.sqrt(a.x*a.x + a.y*a.y + a.z*a.z);
    if (magnitude < 1) return;
    var x = Math.atan2(a.x, Math.sqrt(a.y*a.y + a.z*a.z)) * 180 / Math.PI;
    var y = Math.atan2(a.y, a.z) * 180 / Math.PI;
    emit(x, y);
  }

  window.elibraryTiltNeedsPermission = function () {
    return missing || (ios && !granted && !dismissed &&
      ((window.DeviceOrientationEvent &&
        typeof window.DeviceOrientationEvent.requestPermission === 'function') ||
       (window.DeviceMotionEvent &&
        typeof window.DeviceMotionEvent.requestPermission === 'function')));
  };

  window.elibraryTiltWatch = function (cb) {
    watcher = cb;
  };

  function attach() {
    if (active || !callback || document.hidden) return;
    if (window.elibraryTiltNeedsPermission()) return;
    active = true;
    window.addEventListener('deviceorientation', orientation, {passive: true});
    window.addEventListener('deviceorientationabsolute', absoluteOrientation, {passive: true});
    window.addEventListener('devicemotion', motion, {passive: true});
  }

  function detach() {
    if (!active) return;
    active = false;
    window.removeEventListener('deviceorientation', orientation);
    window.removeEventListener('deviceorientationabsolute', absoluteOrientation);
    window.removeEventListener('devicemotion', motion);
  }

  document.addEventListener('visibilitychange', function () {
    if (document.hidden) {
      detach();
      clearCheck();
    } else {
      attach();
      if (!received) scheduleCheck();
    }
  });

  window.elibraryTiltStart = function (cb) {
    detach();
    callback = cb;
    lastOrientation = 0;
    received = false;
    missing = false;
    attach();
    scheduleCheck();
  };

  window.elibraryTiltStop = function () {
    detach();
    callback = null;
    clearCheck();
    missing = false;
  };

  function request(type) {
    try {
      var eventType = window[type];
      if (eventType && typeof eventType.requestPermission === 'function') {
        return Promise.resolve(eventType.requestPermission()).catch(function () {
          return 'denied';
        });
      }
    } catch (e) {
      return Promise.resolve('denied');
    }
    return null;
  }

  window.elibraryTiltRequest = function (done) {
    // Invoke permission APIs directly in the user's tap handler.
    var orientationRequest = request('DeviceOrientationEvent');
    var motionRequest = request('DeviceMotionEvent');
    var primary = orientationRequest || motionRequest || Promise.resolve('granted');
    primary.then(function (result) {
      var ok = result === 'granted';
      if (ok) {
        granted = true;
        detach();
        attach();
      }
      missing = false;
      dismissed = true;
      clearCheck();
      notify();
      done(ok);
    });
  };
})();
