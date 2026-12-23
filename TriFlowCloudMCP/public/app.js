import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-app.js';
import {
  getAuth,
  GoogleAuthProvider,
  signInWithPopup,
  signOut,
  onAuthStateChanged
} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-auth.js';
import {
  getFirestore,
  doc,
  collection,
  query,
  where,
  onSnapshot
} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-firestore.js';

const OperationType = {
  CREATE: 'create',
  UPDATE: 'update',
  DELETE: 'delete',
  LIST: 'list',
  GET: 'get',
  WRITE: 'write'
};

let auth;
let db;
let unsubState = null;
let unsubWrites = null;
let currentUser = null;

const el = (id) => document.getElementById(id);

function showToast(message) {
  const t = el('toastBanner');
  t.textContent = message;
  t.classList.remove('hidden');
  clearTimeout(showToast._timer);
  showToast._timer = setTimeout(() => t.classList.add('hidden'), 3200);
}

function showBanner(html) {
  const b = el('authFallbackBanner');
  b.innerHTML = html;
  b.classList.remove('hidden');
}

function hideBanner() {
  el('authFallbackBanner').classList.add('hidden');
}

function handleFirestoreError(error, operationType, path) {
  const u = auth?.currentUser;
  const errInfo = {
    error: error instanceof Error ? error.message : String(error),
    operationType,
    path,
    authInfo: {
      userId: u?.uid || null,
      email: u?.email || null,
      emailVerified: u?.emailVerified ?? null,
      isAnonymous: u?.isAnonymous ?? null,
      tenantId: u?.tenantId || null,
      providerInfo: u?.providerData?.map((p) => ({ providerId: p.providerId, email: p.email })) || []
    }
  };
  console.error('Firestore Error: ', JSON.stringify(errInfo));
  showBanner('Unable to sync live data right now. Please sign in again or refresh.');
}

function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

async function handleGoogleSignIn() {
  const standaloneUrl = new URL(window.location.href);
  if (standaloneUrl.hostname === '127.0.0.1') {
    standaloneUrl.hostname = 'localhost';
    window.location.replace(standaloneUrl.toString());
    return;
  }
  if (window.self !== window.top) {
    showBanner(
      `Sign-in requires a top-level browser tab. <a href="${escapeHtml(standaloneUrl.toString())}" target="_blank" rel="noopener noreferrer">Open in Browser to Sign In</a>`
    );
    return;
  }
  hideBanner();
  try {
    await signInWithPopup(auth, new GoogleAuthProvider());
  } catch (err) {
    const code = err?.code || '';
    if (
      code === 'auth/popup-blocked' ||
      code === 'auth/popup-closed-by-user' ||
      code === 'auth/cancelled-popup-request' ||
      code === 'auth/unauthorized-domain'
    ) {
      showBanner(
        `Sign-in popup could not complete (${escapeHtml(code)}). <a href="${escapeHtml(standaloneUrl.toString())}" target="_blank" rel="noopener noreferrer">Open in Browser to Sign In</a>`
      );
    } else {
      showBanner(`Sign-in error: ${escapeHtml(err?.message || String(err))}`);
    }
  }
}

async function authedFetch(url, options = {}) {
  if (!auth.currentUser) {
    await handleGoogleSignIn();
    if (!auth.currentUser) throw new Error('Sign-in required');
  }
  const idToken = await auth.currentUser.getIdToken();
  const headers = {
    'Content-Type': 'application/json',
    Authorization: `Bearer ${idToken}`,
    ...(options.headers || {})
  };
  const resp = await fetch(url, { ...options, headers });
  const data = await resp.json().catch(() => ({}));
  if (!resp.ok) throw new Error(data.error || `Request failed (${resp.status})`);
  return data;
}

async function refreshTokens() {
  const listEl = el('tokenList');
  try {
    const { tokens } = await authedFetch('/api/web/tokens');
    if (!tokens || tokens.length === 0) {
      listEl.innerHTML = '<p class="muted small">No active MCP links yet. Click <strong>+ Generate New MCP Link</strong> above to get started.</p>';
      return;
    }
    listEl.innerHTML = tokens
      .map(
        (t) => `
      <div class="row-item">
        <div>
          <div class="row-title">${escapeHtml(t.label)}</div>
          <div class="row-sub"><code>${escapeHtml(t.prefix)}</code>${t.lastUsedAt ? ` • Last used ${escapeHtml(new Date(t.lastUsedAt).toLocaleString())}` : ' • Not used yet'}</div>
        </div>
        <button class="btn btn-danger btn-sm" data-revoke="${escapeHtml(t.id)}">Revoke</button>
      </div>`
      )
      .join('');

    listEl.querySelectorAll('[data-revoke]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-revoke');
        try {
          await authedFetch(`/api/web/tokens/${encodeURIComponent(id)}`, { method: 'DELETE' });
          showToast('MCP key revoked');
          await refreshTokens();
        } catch (err) {
          showToast(err.message);
        }
      });
    });
  } catch (err) {
    listEl.innerHTML = `<p class="muted small">${escapeHtml(err.message)}</p>`;
  }
}

async function createToken() {
  const label = el('tokenLabelInput').value.trim() || 'iPhone + Claude Mobile';
  try {
    const created = await authedFetch('/api/web/tokens', {
      method: 'POST',
      body: JSON.stringify({ label })
    });
    el('mobileMcpUrlCode').textContent = created.mobileMcpUrl;
    el('syncBaseUrlCode').textContent = created.baseUrl;
    el('rawTokenCode').textContent = created.token;
    el('newTokenBox').classList.remove('hidden');
    showToast('New personal MCP link created!');
    await refreshTokens();
  } catch (err) {
    showToast(err.message);
  }
}

function renderAthleteState(data) {
  if (!data) {
    el('athleteName').textContent = 'Ready for first TriFlow sync';
    el('profileMetrics').innerHTML = '';
    el('syncMeta').textContent = 'Paste your Sync URL & Token into TriFlow Settings on your iPhone or Mac to sync your workouts and races here.';
    el('racesList').innerHTML = '<p class="muted small">No races synced yet.</p>';
    el('workoutsList').innerHTML = '<p class="muted small">No scheduled workouts yet.</p>';
    return;
  }

  el('athleteName').textContent = data.displayName || 'TriFlow Athlete';
  const weightLbs = Math.round((Number(data.weightKg || 75) * 2.20462) * 10) / 10;
  const weightLabel = data.unitSystem === 'metric' ? `${Math.round((data.weightKg || 75) * 10) / 10} kg` : `${weightLbs} lb`;

  el('profileMetrics').innerHTML = `
    <div class="metric-pill"><div class="metric-val">${escapeHtml(data.ftpWatts ?? 196)} W</div><div class="metric-lbl">FTP</div></div>
    <div class="metric-pill"><div class="metric-val">${escapeHtml(data.maxHeartRate ?? 190)} bpm</div><div class="metric-lbl">Max HR</div></div>
    <div class="metric-pill"><div class="metric-val">${escapeHtml(weightLabel)}</div><div class="metric-lbl">Weight</div></div>
    <div class="metric-pill"><div class="metric-val">${escapeHtml((data.recentActivities || []).length)}</div><div class="metric-lbl">Synced Activities</div></div>
  `;

  const updated = data.updatedAt?.toDate ? data.updatedAt.toDate().toLocaleString() : 'Just now';
  el('syncMeta').textContent = `Last synced: ${updated} • Sync revision #${data.revision || 1}`;

  const races = Array.isArray(data.scheduledRaces) ? data.scheduledRaces : [];
  if (races.length === 0) {
    el('racesList').innerHTML = '<p class="muted small">No target races scheduled yet.</p>';
  } else {
    el('racesList').innerHTML = races
      .slice(0, 6)
      .map(
        (r) => `
      <div class="row-item">
        <div>
          <div class="row-title">${escapeHtml(r.name)}</div>
          <div class="row-sub">${escapeHtml(r.dayKey)} • ${escapeHtml(r.category)}${r.goalTime ? ` • Goal: ${escapeHtml(r.goalTime)}` : ''}</div>
        </div>
        <span class="pill pill-gold">Priority ${escapeHtml(r.priority || 'A')}</span>
      </div>`
      )
      .join('');
  }

  const workouts = Array.isArray(data.scheduledWorkouts) ? data.scheduledWorkouts : [];
  const todayKey = new Date().toISOString().slice(0, 10);
  const upcoming = workouts.filter((w) => w.dayKey >= todayKey).slice(0, 8);
  if (upcoming.length === 0) {
    el('workoutsList').innerHTML = '<p class="muted small">No upcoming scheduled workouts yet.</p>';
  } else {
    el('workoutsList').innerHTML = upcoming
      .map(
        (w) => `
      <div class="row-item">
        <div>
          <div class="row-title">${escapeHtml(w.title)}</div>
          <div class="row-sub">${escapeHtml(w.dayKey)} • ${escapeHtml(w.discipline)} • ${escapeHtml(w.plannedDurationMinutes)} min${w.targetPowerWatts ? ` • ${escapeHtml(w.targetPowerWatts)}W` : ''}</div>
        </div>
        <span class="pill pill-muted">${escapeHtml(w.sourceAI || 'Manual')}</span>
      </div>`
      )
      .join('');
  }
}

function renderAIWrites(docs) {
  const container = el('aiWritesList');
  if (!docs || docs.length === 0) {
    container.innerHTML = '<p class="muted small">No remote AI writes recorded yet. When Claude or Antigravity schedules a workout or race, it will appear here with a 1-tap Undo button.</p>';
    return;
  }
  const sorted = [...docs].sort((a, b) => (b.createdAt?.toMillis?.() || 0) - (a.createdAt?.toMillis?.() || 0)).slice(0, 15);
  container.innerHTML = sorted
    .map(
      (w) => `
    <div class="row-item">
      <div>
        <div class="row-title">${escapeHtml(w.summary)}</div>
        <div class="row-sub">${escapeHtml(w.source)} • ${escapeHtml(w.createdAt?.toDate ? w.createdAt.toDate().toLocaleString() : 'Just now')}</div>
      </div>
      ${
        w.isUndone
          ? '<span class="pill pill-muted">Undone</span>'
          : `<button class="btn btn-danger btn-sm" data-undo="${escapeHtml(w.id)}">Undo</button>`
      }
    </div>`
    )
    .join('');

  container.querySelectorAll('[data-undo]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const writeId = btn.getAttribute('data-undo');
      try {
        await authedFetch('/api/web/undo', {
          method: 'POST',
          body: JSON.stringify({ write_id: writeId })
        });
        showToast('AI write undone — calendar restored!');
      } catch (err) {
        showToast(err.message);
      }
    });
  });
}

function wireCopyButtons() {
  document.querySelectorAll('[data-copy]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const targetId = btn.getAttribute('data-copy');
      const text = el(targetId)?.textContent || '';
      if (!text) return;
      await navigator.clipboard.writeText(text);
      showToast('Copied to clipboard');
    });
  });
}

async function boot() {
  const configResp = await fetch('/firebase-config.json');
  const firebaseConfig = await configResp.json();

  const firebaseApp = initializeApp(firebaseConfig);
  auth = getAuth(firebaseApp);
  db = getFirestore(firebaseApp, firebaseConfig.firestoreDatabaseId);

  el('signInBtn').addEventListener('click', handleGoogleSignIn);
  el('heroSignInBtn').addEventListener('click', handleGoogleSignIn);
  el('createTokenBtn').addEventListener('click', createToken);
  wireCopyButtons();

  onAuthStateChanged(auth, (user) => {
    unsubState?.();
    unsubState = null;
    unsubWrites?.();
    unsubWrites = null;
    currentUser = user;

    if (!user) {
      el('signedOutHero').classList.remove('hidden');
      el('dashboard').classList.add('hidden');
      el('authControls').innerHTML = '<button id="signInBtn" class="btn btn-primary">Sign in with Google</button>';
      el('signInBtn').addEventListener('click', handleGoogleSignIn);
      return;
    }

    hideBanner();
    el('signedOutHero').classList.add('hidden');
    el('dashboard').classList.remove('hidden');
    el('authControls').innerHTML = `
      <div class="user-chip">
        <span class="small muted">${escapeHtml(user.email || user.displayName || 'Signed in')}</span>
        <button id="signOutBtn" class="btn btn-secondary btn-sm">Sign Out</button>
      </div>
    `;
    el('signOutBtn').addEventListener('click', () => signOut(auth));

    refreshTokens();

    // Live owner-scoped Firestore listeners (strictly gated inside onAuthStateChanged)
    unsubState = onSnapshot(
      doc(db, 'athlete_states', user.uid),
      (snap) => renderAthleteState(snap.exists() ? snap.data() : null),
      (err) => handleFirestoreError(err, OperationType.GET, `athlete_states/${user.uid}`)
    );

    const writesQuery = query(collection(db, 'ai_writes'), where('ownerId', '==', user.uid));
    unsubWrites = onSnapshot(
      writesQuery,
      (snap) => renderAIWrites(snap.docs.map((d) => ({ id: d.id, ...d.data() }))),
      (err) => handleFirestoreError(err, OperationType.LIST, 'ai_writes')
    );
  });
}

boot().catch((err) => {
  console.error('Boot error:', err);
  showBanner(`Startup error: ${escapeHtml(err.message || String(err))}`);
});
