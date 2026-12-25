const phoneFrame = document.getElementById('phone-preview');
const themeBtn = document.getElementById('btn-preview-theme');
const themeIcon = document.getElementById('pm-theme-icon');
const demoTakeBtn = document.getElementById('btn-demo-take');
const demoSnoozeBtn = document.getElementById('btn-demo-snooze');
const ringText = document.getElementById('pm-ring-text');
const apkMetaLabel = document.getElementById('apk-meta-label');

if (themeBtn && phoneFrame) {
  themeBtn.addEventListener('click', () => {
    const isDark = phoneFrame.dataset.theme === 'dark';
    phoneFrame.dataset.theme = isDark ? 'light' : 'dark';
    themeIcon.textContent = isDark ? '🌙' : '☀️';
  });
}

if (demoTakeBtn && ringText) {
  let taken = false;
  demoTakeBtn.addEventListener('click', () => {
    taken = !taken;
    ringText.textContent = taken ? '100%' : '67%';
    demoTakeBtn.textContent = taken ? '✓ تم التأكيد' : '✓ تم تناول الدواء';
  });
}

if (demoSnoozeBtn) {
  demoSnoozeBtn.addEventListener('click', () => {
    demoSnoozeBtn.textContent = 'مؤجلة 15 د';
    setTimeout(() => {
      demoSnoozeBtn.textContent = 'تأجيل 15 د';
    }, 1800);
  });
}

// Fetch real APK metadata from server API if available
fetch('./api/apk-info')
  .then((r) => (r.ok ? r.json() : null))
  .then((info) => {
    if (info && info.available && apkMetaLabel) {
      apkMetaLabel.textContent = `الإصدار 1.0.0 • الحجم ${info.sizeMB} ميجابايت • أندرويد 7.0+`;
    }
  })
  .catch(() => {});
