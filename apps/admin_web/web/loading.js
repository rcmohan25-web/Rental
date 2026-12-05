// Build 1.6: removes the brand loading screen on the first Flutter frame. A file instead of an inline script so
// the Content-Security-Policy (web/_headers) can allow scripts from this site only.
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('rental-loading');
  if (!el) return;
  el.classList.add('done');
  setTimeout(function () { el.remove(); }, 350);
});
