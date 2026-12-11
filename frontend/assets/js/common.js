/* ============================================================
   SmartAttend - common.js
   API client, auth guard, layout (sidebar/topbar), UI helpers
   ============================================================ */

// ---- API base: same origin by default. Override: localStorage.setItem('api_base','http://IP:8000')
const API_BASE = (localStorage.getItem('api_base') || '') + '/api';

/* ---------- Auth storage ---------- */
const Auth = {
  token: () => localStorage.getItem('sa_token'),
  role:  () => localStorage.getItem('sa_role'),
  user:  () => JSON.parse(localStorage.getItem('sa_user') || 'null'),
  save(data) {
    localStorage.setItem('sa_token', data.access_token);
    localStorage.setItem('sa_role', data.role);
    localStorage.setItem('sa_user', JSON.stringify(data.user));
  },
  setUser(u) { localStorage.setItem('sa_user', JSON.stringify(u)); },
  logout() { ['sa_token', 'sa_role', 'sa_user'].forEach(k => localStorage.removeItem(k)); location.href = '/login.html'; }
};

/* ---------- Fetch wrapper (adds JWT, handles errors) ---------- */
async function errorText(res) {
  const d = await res.json().catch(() => ({}));
  if (Array.isArray(d.detail)) return d.detail.map(x => (x.loc || []).slice(1).join('.') + ': ' + x.msg).join('; ');
  return d.detail || ('Request failed (' + res.status + ')');
}
async function api(path, { method = 'GET', body, form, raw } = {}) {
  const headers = {};
  if (Auth.token()) headers['Authorization'] = 'Bearer ' + Auth.token();
  let payload;
  if (form) payload = form;
  else if (body !== undefined) { headers['Content-Type'] = 'application/json'; payload = JSON.stringify(body); }
  const res = await fetch(API_BASE + path, { method, headers, body: payload });
  if (res.status === 401 && !path.startsWith('/auth/login')) { Auth.logout(); throw new Error('Session expired'); }
  if (!res.ok) throw new Error(await errorText(res));
  return raw ? res : res.json();
}
async function downloadFile(path, fallbackName) {
  const res = await api(path, { raw: true });
  const cd = res.headers.get('Content-Disposition') || '';
  const m = cd.match(/filename="?([^";]+)"?/);
  const blob = await res.blob();
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = m ? m[1] : fallbackName;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 2000);
}

/* ---------- Small helpers ---------- */
const $ = id => document.getElementById(id);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const initials = n => (n || '?').split(/\s+/).map(w => w[0]).slice(0, 2).join('').toUpperCase();
const fmtDate = d => d ? new Date(d).toLocaleDateString('en-IN', { day: '2-digit', month: 'short', year: 'numeric' }) : '-';
const fmtTime = d => d ? new Date(d).toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit', second: '2-digit' }) : '-';
const fmtSize = b => b > 1048576 ? (b / 1048576).toFixed(1) + ' MB' : Math.max(1, Math.round(b / 1024)) + ' KB';
const pctColor = p => p >= 75 ? 'green' : p >= 50 ? '' : 'red';
const pctBadge = p => `<span class="badge ${p >= 75 ? 'badge-success' : p >= 50 ? 'badge-warning' : 'badge-danger'}">${p}%</span>`;
const catBadge = c => `<span class="badge ${{ Exam: 'badge-danger', Holiday: 'badge-success', Event: 'badge-info' }[c] || 'badge-orange'}">${esc(c)}</span>`;

function toast(type, title, msg = '') {
  let box = $('toasts');
  if (!box) { box = document.createElement('div'); box.id = 'toasts'; box.className = 'toast-container'; document.body.appendChild(box); }
  const t = document.createElement('div'); t.className = 'toast ' + type;
  t.innerHTML = `<div style="font-size:18px">${type === 'success' ? '✅' : type === 'error' ? '❌' : 'ℹ️'}</div><div><div class="t">${esc(title)}</div><div class="m">${esc(msg)}</div></div>`;
  box.appendChild(t); setTimeout(() => { t.style.opacity = 0; setTimeout(() => t.remove(), 300); }, 3800);
}
const openModal = id => $(id).classList.add('show');
const closeModal = id => $(id).classList.remove('show');
const charts = {};
function makeChart(id, config) { if (charts[id]) charts[id].destroy(); charts[id] = new Chart($(id), config); return charts[id]; }
function animateBars() { setTimeout(() => document.querySelectorAll('.progress>span[data-w]').forEach(b => b.style.width = b.dataset.w + '%'), 80); }
function emptyRow(cols, icon, msg) { return `<tr><td colspan="${cols}"><div class="empty"><div class="ic">${icon}</div>${msg}</div></td></tr>`; }

/* ---------- Layout: sidebar + topbar injected on every page ---------- */
const NAV = {
  student: [
    ['dashboard.html', '🏠', 'Dashboard'], ['scan-attendance.html', '📷', 'Scan Attendance'],
    ['attendance-history.html', '📅', 'Attendance History'], ['notices.html', '📢', 'Notices'],
    ['notes.html', '📚', 'Notes'], ['classsage.html', '🤖', 'ClassSage'], ['profile.html', '👤', 'Profile']],
  teacher: [
    ['dashboard.html', '📊', 'Dashboard'], ['generate-qr.html', '🔲', 'Generate QR'],
    ['students.html', '👥', 'Students'], ['subjects.html', '📖', 'Subjects'],
    ['reports.html', '📈', 'Reports'], ['upload-notes.html', '📁', 'Upload Notes'],
    ['manage-notices.html', '📢', 'Manage Notices'], ['profile.html', '👤', 'Profile']]
};

function initLayout() {
  const b = document.body, role = b.dataset.role;
  if (!Auth.token() || Auth.role() !== role) { location.href = '/login.html'; return false; }
  const user = Auth.user() || {}, page = b.dataset.page;
  $('sidebar').innerHTML = `
    <div class="sidebar-logo"><div class="logo-icon">📲</div><div class="logo-text">Smart<span>Attend</span></div></div>
    <div class="sidebar-role">${role === 'teacher' ? 'Teacher Panel' : 'Student Portal'}</div>
    <nav class="sidebar-nav"><div class="nav-label">Menu</div>
      ${NAV[role].map(([href, ic, label]) => `<a class="nav-item ${href.replace('.html', '') === page ? 'active' : ''}" href="/${role}/${href}"><span class="nav-icon">${ic}</span>${label}</a>`).join('')}
    </nav>
    <div class="sidebar-footer"><div class="sidebar-user"><div class="avatar">${esc(initials(user.name))}</div>
      <div class="info"><div class="nm">${esc(user.name)}</div><div class="rl">${role}</div></div>
      <button class="btn-logout" title="Logout" onclick="Auth.logout()">⏻</button></div></div>`;
  $('topbar').innerHTML = `
    <div class="topbar-left"><button class="btn-toggle" id="menuBtn">☰</button>
      <div><div class="topbar-title">${esc(b.dataset.title || '')}</div><div class="topbar-sub">${esc(b.dataset.subtitle || '')}</div></div></div>
    <div class="topbar-right"><span class="chip-date">${new Date().toLocaleDateString('en-IN', { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric' })}</span>
      <a href="/${role}/profile.html" class="avatar" title="Profile">${esc(initials(user.name))}</a></div>`;
  const ov = document.createElement('div'); ov.className = 'sidebar-overlay'; ov.id = 'ov'; document.body.appendChild(ov);
  const toggle = () => { $('sidebar').classList.toggle('open'); ov.classList.toggle('show'); };
  $('menuBtn').onclick = toggle; ov.onclick = toggle;
  document.querySelectorAll('.modal-overlay').forEach(m => m.addEventListener('click', e => { if (e.target === m) m.classList.remove('show'); }));
  return true;
}

/* ---------- Shared Profile page (student + teacher) ---------- */
async function initProfilePage() {
  const role = Auth.role();
  const fill = u => {
    $('pName').textContent = u.name; $('pEmail').textContent = u.email;
    $('pAvatar').textContent = initials(u.name);
    $('fName').value = u.name; $('fEmail').value = u.email; $('fPhone').value = u.phone || ''; $('fDept').value = u.department || '';
    if (role === 'student') $('fRoll').value = u.roll_number || '';
  };
  fill(await api('/auth/me'));
  $('profileForm').onsubmit = async e => {
    e.preventDefault();
    try {
      const u = await api('/auth/me', { method: 'PUT', body: { name: $('fName').value, phone: $('fPhone').value, department: $('fDept').value } });
      Auth.setUser(u); fill(u); toast('success', 'Profile updated'); initLayout();
    } catch (err) { toast('error', 'Update failed', err.message); }
  };
  $('pwForm').onsubmit = async e => {
    e.preventDefault();
    if ($('newPw').value !== $('newPw2').value) return toast('error', 'Passwords do not match');
    try {
      await api('/auth/change-password', { method: 'PUT', body: { current_password: $('curPw').value, new_password: $('newPw').value } });
      toast('success', 'Password changed'); e.target.reset();
    } catch (err) { toast('error', 'Could not change password', err.message); }
  };
}
