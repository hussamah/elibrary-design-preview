(function () {
  var active = false;
  var callback = null;
  var lastOrientation = 0;
  var granted = false;
  var ua = navigator.userAgent || '';
  var ios = /iPad|iPhone|iPod/.test(ua) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

  function emit(x, y) {
    if (!active || !callback || !isFinite(x) || !isFinite(y)) return;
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
    return ios && !granted &&
      ((window.DeviceOrientationEvent &&
        typeof window.DeviceOrientationEvent.requestPermission === 'function') ||
       (window.DeviceMotionEvent &&
        typeof window.DeviceMotionEvent.requestPermission === 'function'));
  };

  function attach() {
    if (active || !callback || document.hidden) return;
    if (window.elibraryTiltNeedsPermission()) return;
    active = true;
    window.addEventListener('deviceorientation', orientation, {passive: true});
    window.addEventListener('devicemotion', motion, {passive: true});
  }

  function detach() {
    if (!active) return;
    active = false;
    window.removeEventListener('deviceorientation', orientation);
    window.removeEventListener('devicemotion', motion);
  }

  document.addEventListener('visibilitychange', function () {
    if (document.hidden) detach(); else attach();
  });

  window.elibraryTiltStart = function (cb) {
    detach();
    callback = cb;
    lastOrientation = 0;
    attach();
  };

  window.elibraryTiltStop = function () {
    detach();
    callback = null;
  };

  window.elibraryTiltRequest = function (done) {
    var requests = [];
    try {
      if (window.DeviceOrientationEvent &&
          typeof window.DeviceOrientationEvent.requestPermission === 'function') {
        requests.push(window.DeviceOrientationEvent.requestPermission());
      }
      if (window.DeviceMotionEvent &&
          typeof window.DeviceMotionEvent.requestPermission === 'function') {
        requests.push(window.DeviceMotionEvent.requestPermission());
      }
      Promise.all(requests.map(function (p) {
        return Promise.resolve(p).catch(function () { return 'denied'; });
      })).then(function (results) {
        granted = results.length === 0 || results.indexOf('granted') >= 0;
        if (granted) attach();
        done(granted);
      });
    } catch (e) {
      done(false);
    }
  };
})();
