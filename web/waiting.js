// What stands there until the app has drawn its first picture.
const waiting = document.getElementById('waiting');
if (/^ar\b/i.test(navigator.language)) {
  waiting.lang = 'ar';
  waiting.dir = 'rtl';
  waiting.querySelector('span').textContent = 'يتم فتح Passalong';
}
addEventListener('flutter-first-frame', () => waiting.remove());
