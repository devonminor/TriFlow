import express from 'express';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, FieldValue, Timestamp } from 'firebase-admin/firestore';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const configPath = path.join(__dirname, 'firebase-applet-config.json');
const firebaseConfig = JSON.parse(fs.readFileSync(configPath, 'utf8'));

const adminApp = getApps().length
  ? getApps()[0]
  : initializeApp({ projectId: firebaseConfig.projectId });

const adminAuth = getAuth(adminApp);
const db = getFirestore(adminApp, firebaseConfig.firestoreDatabaseId);

const app = express();
app.set('trust proxy', true);
app.use(express.json({ limit: '4mb' }));

// CORS for mobile/web MCP clients (Claude, Antigravity, Cursor, browser portal)
app.use((req, res, next) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, DELETE, OPTIONS');
  res.setHeader(
    'Access-Control-Allow-Headers',
    'Content-Type, Authorization, X-API-Key, Mcp-Session-Id, Accept'
  );
  if (req.method === 'OPTIONS') {
    return res.status(204).end();
  }
  next();
});

app.use(express.static(path.join(__dirname, 'public')));

// MARK: - Helpers

function sha256Hex(value) {
  return crypto.createHash('sha256').update(value, 'utf8').digest('hex');
}

function getBaseUrl(req) {
  const proto = req.headers['x-forwarded-proto'] || req.protocol || 'https';
  const host = req.headers['x-forwarded-host'] || req.get('host');
  return `${proto}://${host}`;
}

function defaultAthleteState(uid, displayName = 'TriFlow Athlete') {
  return {
    ownerId: uid,
    displayName,
    ftpWatts: 196,
    maxHeartRate: 190,
    weightKg: 75.0,
    heightCm: 178.0,
    unitSystem: 'imperial',
    weeklyTargets: {
      lifting: 4,
      swimming: 3,
      running: 3,
      cycling: 2,
      enabledSupportDisciplines: ['physical_therapy', 'mobility', 'pilates']
    },
    recentActivities: [],
    scheduledWorkouts: [],
    scheduledRaces: [],
    dayStatuses: [],
    revision: 1,
    updatedAt: Timestamp.now()
  };
}

function normalizeDiscipline(raw) {
  const s = String(raw || '').trim().toLowerCase();
  if (s.includes('cycl') || s.includes('bike') || s.includes('ride') || s.includes('kickr') || s.includes('zwift')) return 'cycling';
  if (s.includes('run') || s.includes('jog') || s.includes('track') || s.includes('treadmill')) return 'running';
  if (s.includes('swim') || s.includes('pool') || s.includes('open water')) return 'swimming';
  if (s.includes('lift') || s.includes('strength') || s.includes('gym') || s.includes('weight')) return 'lifting';
  if (s.includes('physical') || s === 'pt' || s.includes('rehab')) return 'physical_therapy';
  if (s.includes('mobil') || s.includes('stretch') || s.includes('foam')) return 'mobility';
  if (s.includes('pilates')) return 'pilates';
  if (s.includes('yoga')) return 'yoga';
  if (s.includes('core')) return 'core_stability';
  if (s.includes('hik')) return 'hiking';
  if (s.includes('walk')) return 'walking';
  return 'cycling';
}

function normalizeRaceCategory(raw) {
  const s = String(raw || '').trim().toLowerCase();
  if (s.includes('sprint')) return 'Sprint Triathlon';
  if (s.includes('70.3') || (s.includes('half') && s.includes('iron'))) return '70.3 / Half Ironman';
  if (s.includes('140.6') || s.includes('full') || s.includes('iron')) return '140.6 / Full Ironman';
  if (s.includes('half') || s.includes('13.1')) return 'Half Marathon';
  if (s.includes('marathon') || s.includes('26.2')) return 'Marathon';
  if (s.includes('10k')) return '10K';
  if (s.includes('5k')) return '5K';
  if (s.includes('run')) return '10K';
  if (s.includes('bike') || s.includes('cycl') || s.includes('fondo')) return 'Cycling Race / Gran Fondo';
  if (s.includes('swim')) return 'Open Water Swim';
  if (s.includes('olympic')) return 'Olympic Triathlon';
  return 'Olympic Triathlon';
}

function normalizeReason(raw) {
  const s = String(raw || '').trim().toLowerCase();
  if (s.includes('vacat') || s.includes('holiday') || s.includes('trip')) return 'vacation';
  if (s.includes('sick') || s.includes('ill') || s.includes('cold') || s.includes('flu')) return 'sick';
  if (s.includes('burn') || s.includes('feel') || s.includes('fatigue') || s.includes('tired')) return 'burnt_out';
  if (s.includes('rest') || s.includes('off')) return 'rest_day';
  if (s.includes('injur') || s.includes('recover') || s.includes('sore')) return 'injury_recovery';
  if (s.includes('travel') || s.includes('work') || s.includes('busy')) return 'travel_work';
  return null;
}

function isValidDayKey(key) {
  return typeof key === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(key);
}

function daysUntilDayKey(dayKey) {
  if (!isValidDayKey(dayKey)) return 0;
  const now = new Date();
  const todayUtc = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  const [y, m, d] = dayKey.split('-').map(Number);
  const targetUtc = Date.UTC(y, m - 1, d);
  return Math.round((targetUtc - todayUtc) / 86400000);
}

function sanitizeUUID(candidate) {
  if (typeof candidate === 'string' && /^[0-9a-fA-F-]{36}$/.test(candidate.trim())) {
    return candidate.trim().toUpperCase();
  }
  return crypto.randomUUID().toUpperCase();
}

function parseWorkoutInput(item, defaultSource) {
  const dayKey = String(item.date || item.day || item.dayKey || '').slice(0, 10);
  if (!isValidDayKey(dayKey)) return null;
  const discipline = normalizeDiscipline(item.discipline);
  const title = String(item.title || `${discipline} Session`).trim().slice(0, 160);
  const durationMinutes = Math.max(5, Math.min(600, Math.round(Number(item.duration_minutes ?? item.plannedDurationMinutes ?? 45) || 45)));
  let plannedDistanceMeters = null;
  if (item.distance_meters != null && Number(item.distance_meters) > 0) {
    plannedDistanceMeters = Number(item.distance_meters);
  } else if (item.plannedDistanceMeters != null && Number(item.plannedDistanceMeters) > 0) {
    plannedDistanceMeters = Number(item.plannedDistanceMeters);
  } else if (item.distance_yards != null && Number(item.distance_yards) > 0) {
    plannedDistanceMeters = Number(item.distance_yards) * 0.9144;
  } else if (item.distance_miles != null && Number(item.distance_miles) > 0) {
    plannedDistanceMeters = Number(item.distance_miles) * 1609.344;
  } else if (item.distance_km != null && Number(item.distance_km) > 0) {
    plannedDistanceMeters = Number(item.distance_km) * 1000;
  }

  const targetPowerWatts = item.target_watts != null
    ? Math.round(Number(item.target_watts))
    : (item.targetPowerWatts != null ? Math.round(Number(item.targetPowerWatts)) : null);

  const workout = {
    id: sanitizeUUID(item.id),
    dayKey,
    discipline,
    title,
    plannedDurationMinutes: durationMinutes,
    targetPowerWatts: Number.isFinite(targetPowerWatts) && targetPowerWatts > 0 ? targetPowerWatts : null,
    targetIntensityLabel: String(item.intensity ?? item.targetIntensityLabel ?? '').trim().slice(0, 100),
    notes: String(item.notes ?? '').trim().slice(0, 1000),
    sourceAI: String(item.source_ai ?? item.sourceAI ?? defaultSource).trim().slice(0, 80),
    isCompleted: Boolean(item.completed ?? item.isCompleted ?? false),
    isIndoor: item.indoor !== undefined ? Boolean(item.indoor) : (item.isIndoor !== undefined ? Boolean(item.isIndoor) : null),
    plannedDistanceMeters,
    isSyncedToAppleFitness: Boolean(item.isSyncedToAppleFitness ?? false)
  };
  if (item.intervals && typeof item.intervals === 'object') {
    workout.intervals = item.intervals;
  }
  if (Array.isArray(item.intervalBlocks)) {
    workout.intervalBlocks = item.intervalBlocks;
  }
  return workout;
}

async function getOrCreateAthleteState(uid, fallbackName = 'TriFlow Athlete') {
  const ref = db.collection('athlete_states').doc(uid);
  const snap = await ref.get();
  if (snap.exists) {
    return { ref, data: snap.data() };
  }
  const initial = defaultAthleteState(uid, fallbackName);
  await ref.set(initial);
  return { ref, data: initial };
}

// MARK: - Auth Middleware

async function requireFirebaseUser(req, res, next) {
  try {
    const authHeader = req.headers.authorization || '';
    if (!authHeader.toLowerCase().startsWith('bearer ')) {
      return res.status(401).json({ error: 'Missing Firebase ID token.' });
    }
    const idToken = authHeader.slice(7).trim();
    const decoded = await adminAuth.verifyIdToken(idToken);
    req.user = decoded;
    next();
  } catch (err) {
    return res.status(401).json({ error: 'Invalid or expired Firebase ID token.' });
  }
}

function extractApiToken(req) {
  if (req.params?.token && req.params.token.trim()) {
    return req.params.token.trim();
  }
  const authHeader = req.headers.authorization || '';
  if (authHeader.toLowerCase().startsWith('bearer ')) {
    return authHeader.slice(7).trim();
  }
  if (typeof req.headers['x-api-key'] === 'string' && req.headers['x-api-key'].trim()) {
    return req.headers['x-api-key'].trim();
  }
  if (typeof req.query?.token === 'string' && req.query.token.trim()) {
    return req.query.token.trim();
  }
  return null;
}

async function resolveTokenOwner(req) {
  const rawToken = extractApiToken(req);
  if (!rawToken) return null;
  const hash = sha256Hex(rawToken);
  const docRef = db.collection('mcp_tokens').doc(hash);
  const snap = await docRef.get();
  if (!snap.exists) return null;
  const data = snap.data();
  if (data.revoked === true || !data.ownerId) return null;
  // Best-effort touch lastUsedAt
  docRef.update({ lastUsedAt: FieldValue.serverTimestamp() }).catch(() => {});
  return { uid: data.ownerId, tokenHash: hash, label: data.label || 'Personal Token' };
}

async function requireApiToken(req, res, next) {
  try {
    const owner = await resolveTokenOwner(req);
    if (!owner) {
      return res.status(401).json({
        error: 'Unauthorized. Provide a valid TriFlow MCP token via Authorization: Bearer <token> or /mcp/<token>.'
      });
    }
    req.tokenOwner = owner;
    next();
  } catch (err) {
    return res.status(500).json({ error: 'Token verification failed.' });
  }
}

// MARK: - Domain Operations (Shared by MCP Tools, REST API, and Web Portal Undo)

async function buildProfilePayload(uid) {
  const { data } = await getOrCreateAthleteState(uid);
  return {
    name: data.displayName || 'TriFlow Athlete',
    ftp_watts: data.ftpWatts ?? 196,
    max_heart_rate_bpm: data.maxHeartRate ?? 190,
    weight_kg: Math.round((Number(data.weightKg ?? 75) * 10)) / 10,
    height_cm: Math.round((Number(data.heightCm ?? 178) * 10)) / 10,
    unit_system: data.unitSystem || 'imperial',
    weekly_targets: data.weeklyTargets || {
      lifting: 4,
      swimming: 3,
      running: 3,
      cycling: 2,
      enabled_support_disciplines: ['physical_therapy', 'mobility', 'pilates']
    },
    revision: data.revision || 1
  };
}

async function buildWorkoutsPayload(uid, limit = 25) {
  const { data } = await getOrCreateAthleteState(uid);
  const clamped = Math.max(1, Math.min(100, Math.round(Number(limit) || 25)));
  const items = Array.isArray(data.recentActivities) ? data.recentActivities.slice(0, clamped) : [];
  return {
    count: items.length,
    workouts: items
  };
}

async function buildCalendarPayload(uid) {
  const { data } = await getOrCreateAthleteState(uid);
  const races = (Array.isArray(data.scheduledRaces) ? data.scheduledRaces : []).map((r) => ({
    id: r.id,
    date: r.dayKey,
    name: r.name,
    category: r.category,
    priority: r.priority || 'A',
    location: r.location || '',
    goal_time: r.goalTime || '',
    notes: r.notes || '',
    days_until: daysUntilDayKey(r.dayKey)
  }));
  const workouts = (Array.isArray(data.scheduledWorkouts) ? data.scheduledWorkouts : []).map((w) => ({
    id: w.id,
    date: w.dayKey,
    discipline: w.discipline,
    title: w.title,
    duration_minutes: w.plannedDurationMinutes,
    target_watts: w.targetPowerWatts ?? undefined,
    distance_meters: w.plannedDistanceMeters ? Math.round(w.plannedDistanceMeters) : undefined,
    intensity: w.targetIntensityLabel || '',
    notes: w.notes || '',
    source: w.sourceAI || 'Manual',
    completed: Boolean(w.isCompleted),
    synced_to_apple_watch: Boolean(w.isSyncedToAppleFitness)
  }));
  const statuses = (Array.isArray(data.dayStatuses) ? data.dayStatuses : []).map((st) => ({
    date: st.dayKey,
    reasons: Array.isArray(st.reasons) ? st.reasons : [],
    note: st.note || ''
  }));
  return {
    revision: data.revision || 1,
    races,
    scheduled_workouts: workouts,
    day_statuses: statuses
  };
}

async function listAIWritesForUser(uid, limit = 30) {
  const snap = await db
    .collection('ai_writes')
    .where('ownerId', '==', uid)
    .get();

  const writes = snap.docs
    .map((doc) => {
      const d = doc.data();
      const createdDate = d.createdAt && typeof d.createdAt.toDate === 'function'
        ? d.createdAt.toDate()
        : new Date();
      return {
        write_id: doc.id,
        timestamp: createdDate.toISOString(),
        createdMs: createdDate.getTime(),
        source: d.source || 'Remote MCP',
        action: d.action || 'write',
        summary: d.summary || '',
        is_undone: Boolean(d.isUndone)
      };
    })
    .sort((a, b) => b.createdMs - a.createdMs)
    .slice(0, limit)
    .map(({ createdMs, ...rest }) => rest);

  return { count: writes.length, writes };
}

async function applyScheduleWrite(uid, body, sourceLabel) {
  const source = String(body.source_ai || sourceLabel || 'Remote MCP').trim().slice(0, 120);
  const rawWorkouts = Array.isArray(body.workouts) ? body.workouts : [];
  const rawStatuses = Array.isArray(body.day_statuses) ? body.day_statuses : [];

  const parsedWorkouts = rawWorkouts.map((w) => parseWorkoutInput(w, source)).filter(Boolean);
  const parsedStatuses = rawStatuses
    .map((s) => {
      const dayKey = String(s.date || s.dayKey || '').slice(0, 10);
      if (!isValidDayKey(dayKey)) return null;
      const reasons = (Array.isArray(s.reasons) ? s.reasons : (s.reason ? [s.reason] : []))
        .map(normalizeReason)
        .filter(Boolean);
      const uniqueReasons = [...new Set(reasons)];
      const note = String(s.note || s.notes || '').trim().slice(0, 500);
      return { dayKey, reasons: uniqueReasons, note };
    })
    .filter(Boolean);

  if (parsedWorkouts.length === 0 && parsedStatuses.length === 0) {
    return { ok: false, payload: { error: 'Provide at least one valid workout or day_status entry with YYYY-MM-DD date.' } };
  }

  const { ref, data } = await getOrCreateAthleteState(uid);
  const beforeSnapshot = {
    scheduledWorkouts: Array.isArray(data.scheduledWorkouts) ? data.scheduledWorkouts : [],
    scheduledRaces: Array.isArray(data.scheduledRaces) ? data.scheduledRaces : [],
    dayStatuses: Array.isArray(data.dayStatuses) ? data.dayStatuses : []
  };

  // Merge workouts (dedupe by dayKey + discipline + title)
  const mergedWorkouts = [...beforeSnapshot.scheduledWorkouts];
  for (const nw of parsedWorkouts) {
    const idx = mergedWorkouts.findIndex(
      (ex) => ex.dayKey === nw.dayKey && ex.discipline === nw.discipline && ex.title.toLowerCase() === nw.title.toLowerCase()
    );
    if (idx >= 0) {
      mergedWorkouts[idx] = { ...nw, id: mergedWorkouts[idx].id };
    } else {
      mergedWorkouts.push(nw);
    }
  }
  mergedWorkouts.sort((a, b) => a.dayKey.localeCompare(b.dayKey));

  // Merge day statuses
  const statusMap = new Map(beforeSnapshot.dayStatuses.map((s) => [s.dayKey, s]));
  for (const st of parsedStatuses) {
    if (st.reasons.length === 0 && !st.note) {
      statusMap.delete(st.dayKey);
    } else {
      statusMap.set(st.dayKey, st);
    }
  }
  const mergedStatuses = Array.from(statusMap.values()).sort((a, b) => a.dayKey.localeCompare(b.dayKey));

  const summaryParts = [];
  if (parsedWorkouts.length > 0) summaryParts.push(`${parsedWorkouts.length} workout${parsedWorkouts.length === 1 ? '' : 's'}`);
  if (parsedStatuses.length > 0) summaryParts.push(`${parsedStatuses.length} day status${parsedStatuses.length === 1 ? '' : 'es'}`);
  const summary = `Scheduled ${summaryParts.join(' & ')}`;

  const writeId = crypto.randomUUID().toUpperCase();
  const nextRevision = (Number(data.revision) || 1) + 1;

  const batch = db.batch();
  batch.set(
    db.collection('ai_writes').doc(writeId),
    {
      ownerId: uid,
      source,
      action: 'schedule_workouts',
      summary,
      isUndone: false,
      beforeSnapshot,
      createdAt: FieldValue.serverTimestamp()
    }
  );
  batch.set(
    ref,
    {
      scheduledWorkouts: mergedWorkouts,
      dayStatuses: mergedStatuses,
      revision: nextRevision,
      updatedAt: FieldValue.serverTimestamp()
    },
    { merge: true }
  );
  await batch.commit();

  return {
    ok: true,
    payload: {
      ok: true,
      write_id: writeId,
      summary,
      workouts_added: parsedWorkouts.length,
      day_statuses_updated: parsedStatuses.length,
      revision: nextRevision,
      sync_note: 'Saved to TriFlow Cloud. Your iPhone/Mac will sync these automatically and push Run/Swim workouts to Apple Watch.'
    }
  };
}

async function applyRaceWrite(uid, body, sourceLabel) {
  const dayKey = String(body.date || body.day || body.dayKey || '').slice(0, 10);
  if (!isValidDayKey(dayKey)) {
    return { ok: false, payload: { error: 'Provide a valid YYYY-MM-DD `date` and `name`.' } };
  }
  const category = normalizeRaceCategory(body.category);
  const name = String(body.name || category).trim().slice(0, 140) || category;
  const rawPriority = String(body.priority || 'A').trim().toUpperCase();
  const priority = ['A', 'B', 'C'].includes(rawPriority) ? rawPriority : 'A';
  const location = String(body.location || '').trim().slice(0, 140);
  const goalTime = String(body.goal_time || body.goalTime || '').trim().slice(0, 60);
  const notes = String(body.notes || '').trim().slice(0, 1000);

  const { ref, data } = await getOrCreateAthleteState(uid);
  const beforeSnapshot = {
    scheduledWorkouts: Array.isArray(data.scheduledWorkouts) ? data.scheduledWorkouts : [],
    scheduledRaces: Array.isArray(data.scheduledRaces) ? data.scheduledRaces : [],
    dayStatuses: Array.isArray(data.dayStatuses) ? data.dayStatuses : []
  };

  const race = {
    id: sanitizeUUID(body.id),
    dayKey,
    name,
    category,
    priority,
    location,
    goalTime,
    notes
  };

  const mergedRaces = [...beforeSnapshot.scheduledRaces, race].sort((a, b) => a.dayKey.localeCompare(b.dayKey));
  const summary = `Scheduled ${priority} Race: ${name} (${dayKey})`;
  const writeId = crypto.randomUUID().toUpperCase();
  const nextRevision = (Number(data.revision) || 1) + 1;

  const batch = db.batch();
  batch.set(db.collection('ai_writes').doc(writeId), {
    ownerId: uid,
    source: String(body.source_ai || sourceLabel || 'Remote MCP').trim().slice(0, 120),
    action: 'schedule_race',
    summary,
    isUndone: false,
    beforeSnapshot,
    createdAt: FieldValue.serverTimestamp()
  });
  batch.set(
    ref,
    {
      scheduledRaces: mergedRaces,
      revision: nextRevision,
      updatedAt: FieldValue.serverTimestamp()
    },
    { merge: true }
  );
  await batch.commit();

  return {
    ok: true,
    payload: {
      ok: true,
      write_id: writeId,
      race_id: race.id,
      summary,
      revision: nextRevision
    }
  };
}

async function applyDayStatusWrite(uid, body, sourceLabel) {
  const dayKey = String(body.date || body.day || body.dayKey || '').slice(0, 10);
  if (!isValidDayKey(dayKey)) {
    return { ok: false, payload: { error: 'Provide a valid YYYY-MM-DD `date`.' } };
  }
  const rawReasons = Array.isArray(body.reasons)
    ? body.reasons
    : (typeof body.reason === 'string' ? body.reason.split(/[,/+]/) : []);
  const reasons = [...new Set(rawReasons.map(normalizeReason).filter(Boolean))];
  const note = String(body.note || body.notes || '').trim().slice(0, 500);

  const { ref, data } = await getOrCreateAthleteState(uid);
  const beforeSnapshot = {
    scheduledWorkouts: Array.isArray(data.scheduledWorkouts) ? data.scheduledWorkouts : [],
    scheduledRaces: Array.isArray(data.scheduledRaces) ? data.scheduledRaces : [],
    dayStatuses: Array.isArray(data.dayStatuses) ? data.dayStatuses : []
  };

  const statusMap = new Map(beforeSnapshot.dayStatuses.map((s) => [s.dayKey, s]));
  let summary;
  if (reasons.length === 0 && !note) {
    statusMap.delete(dayKey);
    summary = `Cleared day status on ${dayKey}`;
  } else {
    statusMap.set(dayKey, { dayKey, reasons, note });
    summary = `Marked ${dayKey} (${reasons.join(' + ') || 'Note'})`;
  }
  const mergedStatuses = Array.from(statusMap.values()).sort((a, b) => a.dayKey.localeCompare(b.dayKey));
  const writeId = crypto.randomUUID().toUpperCase();
  const nextRevision = (Number(data.revision) || 1) + 1;

  const batch = db.batch();
  batch.set(db.collection('ai_writes').doc(writeId), {
    ownerId: uid,
    source: String(body.source_ai || sourceLabel || 'Remote MCP').trim().slice(0, 120),
    action: 'set_day_status',
    summary,
    isUndone: false,
    beforeSnapshot,
    createdAt: FieldValue.serverTimestamp()
  });
  batch.set(
    ref,
    {
      dayStatuses: mergedStatuses,
      revision: nextRevision,
      updatedAt: FieldValue.serverTimestamp()
    },
    { merge: true }
  );
  await batch.commit();

  return {
    ok: true,
    payload: {
      ok: true,
      write_id: writeId,
      summary,
      revision: nextRevision
    }
  };
}

async function applyUndoWrite(uid, requestedWriteId) {
  let targetDoc = null;
  if (requestedWriteId) {
    const snap = await db.collection('ai_writes').doc(String(requestedWriteId)).get();
    if (snap.exists && snap.data().ownerId === uid && !snap.data().isUndone) {
      targetDoc = snap;
    }
  } else {
    const allSnap = await db.collection('ai_writes').where('ownerId', '==', uid).get();
    const candidates = allSnap.docs
      .filter((d) => !d.data().isUndone)
      .sort((a, b) => {
        const ta = a.data().createdAt?.toMillis?.() || 0;
        const tb = b.data().createdAt?.toMillis?.() || 0;
        return tb - ta;
      });
    targetDoc = candidates[0] || null;
  }

  if (!targetDoc) {
    return { ok: false, payload: { error: 'No matching active AI write found to undo.' } };
  }

  const writeData = targetDoc.data();
  const snapshot = writeData.beforeSnapshot || {};
  const { ref, data } = await getOrCreateAthleteState(uid);
  const nextRevision = (Number(data.revision) || 1) + 1;

  const batch = db.batch();
  batch.update(targetDoc.ref, {
    isUndone: true,
    undoneAt: FieldValue.serverTimestamp()
  });
  batch.set(
    ref,
    {
      scheduledWorkouts: Array.isArray(snapshot.scheduledWorkouts) ? snapshot.scheduledWorkouts : [],
      scheduledRaces: Array.isArray(snapshot.scheduledRaces) ? snapshot.scheduledRaces : [],
      dayStatuses: Array.isArray(snapshot.dayStatuses) ? snapshot.dayStatuses : [],
      revision: nextRevision,
      updatedAt: FieldValue.serverTimestamp()
    },
    { merge: true }
  );
  await batch.commit();

  return {
    ok: true,
    payload: {
      ok: true,
      undone_write_id: targetDoc.id,
      summary: writeData.summary || '',
      revision: nextRevision
    }
  };
}

// MARK: - MCP Tool Definitions (100% Parity with TriFlow iOS/macOS)

const MCP_TOOLS = [
  {
    name: 'get_athlete_profile',
    description: "Pull the athlete's TriFlow profile including FTP, max heart rate, weight, units, and weekly triathlon & recovery targets.",
    inputSchema: { type: 'object', properties: {} }
  },
  {
    name: 'get_recent_activities',
    description: 'Pull recent completed workouts synced from Apple Health, Strava, and Wahoo KICKR rides.',
    inputSchema: {
      type: 'object',
      properties: {
        limit: { type: 'integer', description: 'Maximum number of workouts to return (1-100, default 25).' }
      }
    }
  },
  {
    name: 'get_training_calendar',
    description: 'Pull scheduled workouts (cycling, running, swimming, strength, recovery), upcoming target races, and marked missed/off days.',
    inputSchema: { type: 'object', properties: {} }
  },
  {
    name: 'schedule_workouts',
    description: "Write scheduled cycling, running, or swimming workouts (with optional structured intervals) and/or off days into TriFlow's calendar. Every write is logged so the user can Undo it in 1 tap from Settings or the web portal.",
    inputSchema: {
      type: 'object',
      properties: {
        source_ai: { type: 'string', description: 'Name of the AI client (e.g. Claude, Antigravity, ChatGPT, Gemini).' },
        workouts: {
          type: 'array',
          items: {
            type: 'object',
            properties: {
              date: { type: 'string', description: 'YYYY-MM-DD local date' },
              discipline: { type: 'string', description: 'cycling, running, swimming, lifting, physical_therapy, mobility, pilates, yoga, core_stability, walking, hiking' },
              title: { type: 'string' },
              duration_minutes: { type: 'integer' },
              target_watts: { type: 'integer' },
              distance_yards: { type: 'number' },
              distance_miles: { type: 'number' },
              distance_meters: { type: 'number' },
              indoor: { type: 'boolean' },
              intensity: { type: 'string' },
              notes: { type: 'string' },
              intervals: { type: 'object', description: 'Optional structured warmup, blocks (iterations + steps), and cooldown for Apple Watch Run/Swim sync.' }
            },
            required: ['date', 'discipline', 'title']
          }
        },
        day_statuses: {
          type: 'array',
          items: {
            type: 'object',
            properties: {
              date: { type: 'string' },
              reasons: { type: 'array', items: { type: 'string' } },
              note: { type: 'string' }
            },
            required: ['date']
          }
        }
      }
    }
  },
  {
    name: 'schedule_race',
    description: "Add a target race (e.g., 5K, 10K, Half Marathon, Marathon, Sprint/Olympic/70.3/140.6 Triathlon) to TriFlow's calendar with priority and countdown. Undoable in Settings.",
    inputSchema: {
      type: 'object',
      properties: {
        date: { type: 'string', description: 'YYYY-MM-DD race date' },
        name: { type: 'string' },
        category: { type: 'string', description: 'Sprint Triathlon, Olympic Triathlon, 70.3, 140.6, 5K, 10K, Half Marathon, Marathon, Cycling Race, Open Water Swim' },
        priority: { type: 'string', description: 'A, B, or C' },
        location: { type: 'string' },
        goal_time: { type: 'string' },
        notes: { type: 'string' }
      },
      required: ['date', 'name']
    }
  },
  {
    name: 'set_day_status',
    description: 'Mark or clear a past/future calendar day as missed or off with one or more reasons (vacation, sick, burnt_out, rest_day, injury_recovery, travel_work) and a custom note. Undoable in Settings.',
    inputSchema: {
      type: 'object',
      properties: {
        date: { type: 'string', description: 'YYYY-MM-DD' },
        reasons: { type: 'array', items: { type: 'string' } },
        note: { type: 'string' }
      },
      required: ['date']
    }
  },
  {
    name: 'list_ai_writes',
    description: "List recent AI write operations recorded in TriFlow's audit log.",
    inputSchema: { type: 'object', properties: {} }
  },
  {
    name: 'undo_ai_write',
    description: 'Undo a specific AI write by write_id (or the most recent active AI write if omitted).',
    inputSchema: {
      type: 'object',
      properties: {
        write_id: { type: 'string', description: 'UUID of the AI write record to revert.' }
      }
    }
  }
];

async function executeMCPTool(uid, name, args = {}) {
  switch (name) {
    case 'get_athlete_profile':
      return { ok: true, payload: await buildProfilePayload(uid) };
    case 'get_recent_activities':
      return { ok: true, payload: await buildWorkoutsPayload(uid, args.limit ?? 25) };
    case 'get_training_calendar':
      return { ok: true, payload: await buildCalendarPayload(uid) };
    case 'schedule_workouts':
      return await applyScheduleWrite(uid, args, 'Remote MCP');
    case 'schedule_race':
      return await applyRaceWrite(uid, args, 'Remote MCP');
    case 'set_day_status':
      return await applyDayStatusWrite(uid, args, 'Remote MCP');
    case 'list_ai_writes':
      return { ok: true, payload: await listAIWritesForUser(uid) };
    case 'undo_ai_write':
      return await applyUndoWrite(uid, args.write_id || args.writeId);
    default:
      return { ok: false, payload: { error: `Unknown MCP tool: ${name}` } };
  }
}

async function handleMcpPost(req, res) {
  const uid = req.tokenOwner.uid;
  const rpc = req.body;
  if (!rpc || typeof rpc !== 'object' || typeof rpc.method !== 'string') {
    return res.status(400).json({
      jsonrpc: '2.0',
      id: null,
      error: { code: -32600, message: 'Invalid JSON-RPC 2.0 request' }
    });
  }

  const id = rpc.id !== undefined ? rpc.id : null;
  const params = rpc.params && typeof rpc.params === 'object' ? rpc.params : {};

  switch (rpc.method) {
    case 'initialize': {
      const requestedVersion = typeof params.protocolVersion === 'string' ? params.protocolVersion : '2025-03-26';
      const supportedVersions = ['2025-03-26', '2024-11-05'];
      const protocolVersion = supportedVersions.includes(requestedVersion) ? requestedVersion : '2025-03-26';
      res.setHeader('Mcp-Session-Id', crypto.randomUUID());
      return res.status(200).json({
        jsonrpc: '2.0',
        id,
        result: {
          protocolVersion,
          capabilities: { tools: { listChanged: false } },
          serverInfo: { name: 'triflow-remote-mcp', version: '1.0.0' }
        }
      });
    }

    case 'notifications/initialized':
      return res.status(202).end();

    case 'ping':
      return res.status(200).json({ jsonrpc: '2.0', id, result: {} });

    case 'tools/list':
      return res.status(200).json({
        jsonrpc: '2.0',
        id,
        result: { tools: MCP_TOOLS }
      });

    case 'tools/call': {
      const toolName = params.name;
      if (typeof toolName !== 'string' || !toolName) {
        return res.status(200).json({
          jsonrpc: '2.0',
          id,
          error: { code: -32602, message: 'Missing tool name' }
        });
      }
      try {
        const result = await executeMCPTool(uid, toolName, params.arguments || {});
        return res.status(200).json({
          jsonrpc: '2.0',
          id,
          result: {
            content: [{ type: 'text', text: JSON.stringify(result.payload, null, 2) }],
            isError: !result.ok
          }
        });
      } catch (err) {
        return res.status(200).json({
          jsonrpc: '2.0',
          id,
          result: {
            content: [{ type: 'text', text: JSON.stringify({ error: err.message || 'Tool execution error' }) }],
            isError: true
          }
        });
      }
    }

    default:
      return res.status(200).json({
        jsonrpc: '2.0',
        id,
        error: { code: -32601, message: `Method not found: ${rpc.method}` }
      });
  }
}

function handleMcpGet(req, res) {
  const accept = String(req.headers.accept || '');
  if (accept.includes('text/event-stream')) {
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    res.write(': connected\n\n');
    const timer = setInterval(() => {
      res.write(': ping\n\n');
    }, 25000);
    req.on('close', () => clearInterval(timer));
    return;
  }
  return res.status(200).json({
    name: 'triflow-remote-mcp',
    version: '1.0.0',
    transport: 'streamable-http',
    status: 'ready',
    tools: MCP_TOOLS.map((t) => t.name)
  });
}

// MARK: - Public Health & Web SDK Config

app.get('/health', (_req, res) => {
  res.json({ status: 'ok', app: 'TriFlow', mcp_endpoint: '/mcp', api_version: 'v1' });
});

app.get('/api/v1/health', (_req, res) => {
  res.json({ status: 'ok', app: 'TriFlow', mcp_endpoint: '/mcp', api_version: 'v1' });
});

app.get('/firebase-config.json', (_req, res) => {
  res.json({
    apiKey: firebaseConfig.apiKey,
    authDomain: firebaseConfig.authDomain,
    projectId: firebaseConfig.projectId,
    appId: firebaseConfig.appId,
    firestoreDatabaseId: firebaseConfig.firestoreDatabaseId
  });
});

// MARK: - Streamable HTTP Remote MCP Routes (Header Auth OR Token-in-Path for Mobile Clients)

app.post('/mcp', requireApiToken, handleMcpPost);
app.post('/mcp/:token', requireApiToken, handleMcpPost);
app.get('/mcp', requireApiToken, handleMcpGet);
app.get('/mcp/:token', requireApiToken, handleMcpGet);
app.delete('/mcp', requireApiToken, (_req, res) => res.status(200).json({ ok: true }));
app.delete('/mcp/:token', requireApiToken, (_req, res) => res.status(200).json({ ok: true }));

// MARK: - TriFlow iOS/macOS Two-Way Sync & REST API

app.post('/api/v1/sync', requireApiToken, async (req, res) => {
  try {
    const uid = req.tokenOwner.uid;
    const body = req.body || {};
    const { ref, data: existing } = await getOrCreateAthleteState(uid, body.profile?.name || 'TriFlow Athlete');

    const serverRev = Number(existing.revision) || 1;
    const clientRev = Number(body.last_synced_revision ?? 0) || 0;
    const forceLocalCalendar = Boolean(body.force_local_calendar);

    const updateDoc = {
      ownerId: uid,
      updatedAt: FieldValue.serverTimestamp()
    };

    // Always refresh athlete profile & recent completed activities from iPhone/Mac (Apple Health / Strava / KICKR source of truth)
    if (body.profile && typeof body.profile === 'object') {
      if (typeof body.profile.name === 'string') updateDoc.displayName = body.profile.name.slice(0, 120);
      if (Number.isFinite(Number(body.profile.ftp_watts))) updateDoc.ftpWatts = Number(body.profile.ftp_watts);
      if (Number.isFinite(Number(body.profile.max_heart_rate_bpm))) updateDoc.maxHeartRate = Number(body.profile.max_heart_rate_bpm);
      if (Number.isFinite(Number(body.profile.weight_kg))) updateDoc.weightKg = Number(body.profile.weight_kg);
      if (Number.isFinite(Number(body.profile.height_cm))) updateDoc.heightCm = Number(body.profile.height_cm);
      if (typeof body.profile.unit_system === 'string') updateDoc.unitSystem = body.profile.unit_system.slice(0, 16);
      if (body.profile.weekly_targets && typeof body.profile.weekly_targets === 'object') {
        updateDoc.weeklyTargets = body.profile.weekly_targets;
      }
    }

    if (Array.isArray(body.recent_activities)) {
      updateDoc.recentActivities = body.recent_activities.slice(0, 100);
    }

    // Calendar reconciliation:
    // - If the server has NO newer AI writes (clientRev >= serverRev) OR this is initial seed (server has empty calendar & rev === 1),
    //   accept the iPhone/Mac's local calendar as canonical.
    // - Otherwise, keep the server's newer AI-modified calendar so remote AI writes/undos immediately flow down to the phone!
    const serverCalendarEmpty =
      (!existing.scheduledWorkouts || existing.scheduledWorkouts.length === 0) &&
      (!existing.scheduledRaces || existing.scheduledRaces.length === 0) &&
      (!existing.dayStatuses || existing.dayStatuses.length === 0);

    let canonicalWorkouts = Array.isArray(existing.scheduledWorkouts) ? existing.scheduledWorkouts : [];
    let canonicalRaces = Array.isArray(existing.scheduledRaces) ? existing.scheduledRaces : [];
    let canonicalStatuses = Array.isArray(existing.dayStatuses) ? existing.dayStatuses : [];
    let finalRevision = serverRev;
    let pulledNewerServerCalendar = false;

    const acceptClientCalendar = forceLocalCalendar || clientRev >= serverRev || (clientRev === 0 && serverCalendarEmpty);

    if (acceptClientCalendar) {
      if (Array.isArray(body.scheduled_workouts)) {
        canonicalWorkouts = body.scheduled_workouts.slice(0, 400);
        updateDoc.scheduledWorkouts = canonicalWorkouts;
      }
      if (Array.isArray(body.scheduled_races)) {
        canonicalRaces = body.scheduled_races.slice(0, 100);
        updateDoc.scheduledRaces = canonicalRaces;
      }
      if (Array.isArray(body.day_statuses)) {
        canonicalStatuses = body.day_statuses.slice(0, 400);
        updateDoc.dayStatuses = canonicalStatuses;
      }
      finalRevision = Math.max(serverRev, clientRev);
      updateDoc.revision = finalRevision;
    } else {
      pulledNewerServerCalendar = true;
    }

    await ref.set(updateDoc, { merge: true });
    const writesPayload = await listAIWritesForUser(uid, 30);

    return res.json({
      ok: true,
      revision: finalRevision,
      pulled_newer_server_calendar: pulledNewerServerCalendar,
      scheduled_workouts: canonicalWorkouts,
      scheduled_races: canonicalRaces,
      day_statuses: canonicalStatuses,
      ai_writes: writesPayload.writes
    });
  } catch (err) {
    console.error('Sync error:', err);
    return res.status(500).json({ error: 'Sync failed.' });
  }
});

app.get('/api/v1/profile', requireApiToken, async (req, res) => {
  res.json(await buildProfilePayload(req.tokenOwner.uid));
});

app.get('/api/v1/workouts', requireApiToken, async (req, res) => {
  res.json(await buildWorkoutsPayload(req.tokenOwner.uid, req.query.limit ?? 25));
});

app.get('/api/v1/calendar', requireApiToken, async (req, res) => {
  res.json(await buildCalendarPayload(req.tokenOwner.uid));
});

app.get('/api/v1/ai-writes', requireApiToken, async (req, res) => {
  res.json(await listAIWritesForUser(req.tokenOwner.uid));
});

app.post('/api/v1/schedule', requireApiToken, async (req, res) => {
  const result = await applyScheduleWrite(req.tokenOwner.uid, req.body || {}, 'REST API');
  res.status(result.ok ? 200 : 400).json(result.payload);
});

app.post('/api/v1/races', requireApiToken, async (req, res) => {
  const result = await applyRaceWrite(req.tokenOwner.uid, req.body || {}, 'REST API');
  res.status(result.ok ? 200 : 400).json(result.payload);
});

app.post('/api/v1/day-status', requireApiToken, async (req, res) => {
  const result = await applyDayStatusWrite(req.tokenOwner.uid, req.body || {}, 'REST API');
  res.status(result.ok ? 200 : 400).json(result.payload);
});

app.post('/api/v1/undo', requireApiToken, async (req, res) => {
  const result = await applyUndoWrite(req.tokenOwner.uid, req.body?.write_id || req.body?.writeId);
  res.status(result.ok ? 200 : 400).json(result.payload);
});

// MARK: - Authenticated Web Portal Routes (Firebase ID Token via Admin SDK verifyIdToken)

app.get('/api/web/tokens', requireFirebaseUser, async (req, res) => {
  try {
    const uid = req.user.uid;
    const snap = await db.collection('mcp_tokens').where('ownerId', '==', uid).get();
    const tokens = snap.docs
      .map((doc) => {
        const d = doc.data();
        return {
          id: doc.id,
          label: d.label || 'Personal Token',
          prefix: d.prefix || 'tf_live_***',
          revoked: Boolean(d.revoked),
          createdAt: d.createdAt?.toDate?.()?.toISOString?.() || null,
          lastUsedAt: d.lastUsedAt?.toDate?.()?.toISOString?.() || null
        };
      })
      .filter((t) => !t.revoked)
      .sort((a, b) => (b.createdAt || '').localeCompare(a.createdAt || ''));
    res.json({ tokens });
  } catch (err) {
    res.status(500).json({ error: 'Failed to load tokens.' });
  }
});

app.post('/api/web/tokens', requireFirebaseUser, async (req, res) => {
  try {
    const uid = req.user.uid;
    const label = String(req.body?.label || 'iPhone + Mobile AI').trim().slice(0, 80) || 'Personal Token';
    await getOrCreateAthleteState(uid, req.user.name || req.user.email || 'TriFlow Athlete');

    const rawToken = `tf_live_${crypto.randomBytes(24).toString('hex')}`;
    const tokenHash = sha256Hex(rawToken);
    const prefix = `${rawToken.slice(0, 14)}...${rawToken.slice(-4)}`;

    await db.collection('mcp_tokens').doc(tokenHash).set({
      ownerId: uid,
      label,
      prefix,
      revoked: false,
      createdAt: FieldValue.serverTimestamp(),
      lastUsedAt: null
    });

    const baseUrl = getBaseUrl(req);
    res.status(201).json({
      id: tokenHash,
      label,
      prefix,
      token: rawToken,
      baseUrl,
      mobileMcpUrl: `${baseUrl}/mcp/${rawToken}`,
      headerMcpUrl: `${baseUrl}/mcp`
    });
  } catch (err) {
    console.error('Create token error:', err);
    res.status(500).json({ error: 'Failed to create token.' });
  }
});

app.delete('/api/web/tokens/:tokenHash', requireFirebaseUser, async (req, res) => {
  try {
    const uid = req.user.uid;
    const docRef = db.collection('mcp_tokens').doc(String(req.params.tokenHash));
    const snap = await docRef.get();
    if (!snap.exists || snap.data().ownerId !== uid) {
      return res.status(404).json({ error: 'Token not found.' });
    }
    await docRef.update({ revoked: true });
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: 'Failed to revoke token.' });
  }
});

app.post('/api/web/undo', requireFirebaseUser, async (req, res) => {
  const result = await applyUndoWrite(req.user.uid, req.body?.write_id || req.body?.writeId);
  res.status(result.ok ? 200 : 400).json(result.payload);
});

// MARK: - Natural AI Coach Voice TTS (Google Cloud Chirp 3 HD + Neural2 Fallback)

const COACH_VOICES = {
  maya: { primary: 'en-US-Chirp3-HD-Aoede', fallback: 'en-US-Neural2-F', languageCode: 'en-US' },
  alex: { primary: 'en-US-Chirp3-HD-Fenrir', fallback: 'en-US-Neural2-D', languageCode: 'en-US' },
  sam: { primary: 'en-US-Chirp3-HD-Leda', fallback: 'en-US-Neural2-C', languageCode: 'en-US' },
  marcus: { primary: 'en-US-Chirp3-HD-Puck', fallback: 'en-US-Neural2-J', languageCode: 'en-US' }
};

const ttsAudioCache = new Map();
const TTS_CACHE_MAX_ITEMS = 250;
const ttsRateBuckets = new Map();
let cachedGcpAccessToken = null;
let cachedGcpTokenExpiresAt = 0;

async function getGcpAccessToken() {
  const now = Date.now();
  if (cachedGcpAccessToken && now < cachedGcpTokenExpiresAt - 60_000) {
    return cachedGcpAccessToken;
  }
  const resp = await fetch(
    'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token',
    { headers: { 'Metadata-Flavor': 'Google' } }
  );
  if (!resp.ok) {
    throw new Error(`Metadata token error (${resp.status})`);
  }
  const data = await resp.json();
  cachedGcpAccessToken = data.access_token;
  cachedGcpTokenExpiresAt = now + Number(data.expires_in || 3000) * 1000;
  return cachedGcpAccessToken;
}

async function synthesizeGoogleTTS(text, voiceName, languageCode, accessToken) {
  const isChirp = voiceName.includes('Chirp');
  const audioConfig = isChirp
    ? { audioEncoding: 'MP3' }
    : { audioEncoding: 'MP3', speakingRate: 1.02 };

  const resp = await fetch('https://texttospeech.googleapis.com/v1/text:synthesize', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
      'x-goog-user-project': firebaseConfig.projectId
    },
    body: JSON.stringify({
      input: { text },
      voice: { languageCode, name: voiceName },
      audioConfig
    })
  });

  if (!resp.ok) {
    const errText = await resp.text().catch(() => '');
    throw new Error(`TTS HTTP ${resp.status}: ${errText.slice(0, 200)}`);
  }
  const json = await resp.json();
  if (!json.audioContent) {
    throw new Error('Empty audioContent from Cloud TTS');
  }
  return Buffer.from(json.audioContent, 'base64');
}

function checkTtsRateLimit(ip) {
  const now = Date.now();
  const windowMs = 60_000;
  const maxPerMin = 45;
  const entry = ttsRateBuckets.get(ip) || { count: 0, resetAt: now + windowMs };
  if (now > entry.resetAt) {
    entry.count = 0;
    entry.resetAt = now + windowMs;
  }
  entry.count += 1;
  ttsRateBuckets.set(ip, entry);
  if (ttsRateBuckets.size > 2000) {
    for (const [k, v] of ttsRateBuckets.entries()) {
      if (now > v.resetAt) ttsRateBuckets.delete(k);
    }
  }
  return entry.count <= maxPerMin;
}

app.post('/api/v1/tts', async (req, res) => {
  try {
    const ip = req.ip || req.socket?.remoteAddress || 'unknown';
    if (!checkTtsRateLimit(ip)) {
      return res.status(429).json({ error: 'Rate limit exceeded. Try again shortly.' });
    }

    const rawText = String(req.body?.text || '').replace(/\s+/g, ' ').trim();
    if (!rawText) {
      return res.status(400).json({ error: 'Missing text' });
    }
    const text = rawText.slice(0, 320);
    const requestedVoice = String(req.body?.voice || 'alex').trim().toLowerCase();
    const spec = COACH_VOICES[requestedVoice] || COACH_VOICES.alex;
    const cacheKey = `${requestedVoice}:${text}`;

    const cached = ttsAudioCache.get(cacheKey);
    if (cached) {
      ttsAudioCache.delete(cacheKey);
      ttsAudioCache.set(cacheKey, cached);
      res.setHeader('Content-Type', 'audio/mpeg');
      res.setHeader('Cache-Control', 'public, max-age=2592000');
      res.setHeader('X-TriFlow-Voice', cached.voiceUsed);
      res.setHeader('X-TriFlow-Cache', 'HIT');
      return res.send(cached.buffer);
    }

    const accessToken = await getGcpAccessToken();
    let buffer;
    let voiceUsed = spec.primary;
    try {
      buffer = await synthesizeGoogleTTS(text, spec.primary, spec.languageCode, accessToken);
    } catch (primaryErr) {
      console.warn(`Primary TTS voice ${spec.primary} failed, falling back to ${spec.fallback}:`, primaryErr.message);
      voiceUsed = spec.fallback;
      buffer = await synthesizeGoogleTTS(text, spec.fallback, spec.languageCode, accessToken);
    }

    if (ttsAudioCache.size >= TTS_CACHE_MAX_ITEMS) {
      const oldestKey = ttsAudioCache.keys().next().value;
      if (oldestKey) ttsAudioCache.delete(oldestKey);
    }
    ttsAudioCache.set(cacheKey, { buffer, voiceUsed });

    res.setHeader('Content-Type', 'audio/mpeg');
    res.setHeader('Cache-Control', 'public, max-age=2592000');
    res.setHeader('X-TriFlow-Voice', voiceUsed);
    res.setHeader('X-TriFlow-Cache', 'MISS');
    return res.send(buffer);
  } catch (err) {
    console.error('TTS error:', err);
    return res.status(502).json({ error: 'Voice synthesis temporarily unavailable.' });
  }
});

// SPA fallback
app.get('*', (_req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

const port = Number(process.env.PORT || 8080);
const host = process.env.K_SERVICE ? '0.0.0.0' : '127.0.0.1';
app.listen(port, host, () => {
  console.log(`TriFlow Remote MCP server listening on http://localhost:${port}`);
});
