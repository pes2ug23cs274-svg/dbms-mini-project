// server.js (role-enforced)
require('dotenv').config();
const express = require('express');
const mysql = require('mysql2/promise');
const session = require('express-session');
const path = require('path');
const cors = require('cors');

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors({ origin: `http://localhost:${PORT}`, credentials: true }));
app.use(express.json());
app.use(express.urlencoded({ extended: false }));

app.use(session({
  secret: process.env.SESSION_SECRET || 'demo-secret',
  resave: false,
  saveUninitialized: false,
  cookie: { secure: false, sameSite: 'lax' }
}));

app.use(express.static(path.join(__dirname, 'public')));

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  user: process.env.DB_USER || 'leave_user',
  password: process.env.DB_PASS || '13jesus1234',
  database: process.env.DB_NAME || 'StudentLeaveManagement',
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  multipleStatements: true,
  dateStrings: true
});

async function callProcRows(proc, params = []) {
  const conn = await pool.getConnection();
  try {
    const placeholders = params.map(_ => '?').join(',');
    const sql = `CALL ${proc}(${placeholders})`;
    const [results] = await conn.query(sql, params);
    return Array.isArray(results) && Array.isArray(results[0]) ? results[0] : results;
  } finally {
    conn.release();
  }
}

// session info
app.get('/api/session', (req, res) => res.json({ ok: !!req.session.user, user: req.session.user || null }));

// login
app.post('/api/login', async (req, res) => {
  try {
    const { role, id } = req.body;
    if (!role || !id) return res.status(400).json({ ok: false, msg: 'role and id required' });
    const numericId = Number(id);
    if (!Number.isInteger(numericId)) return res.status(400).json({ ok: false, msg: 'id must be integer' });

    const proc = role === 'Student' ? 'sp_get_student_details' : 'sp_get_faculty_details';
    const rows = await callProcRows(proc, [numericId]);
    const user = rows && rows[0] ? rows[0] : null;
    if (!user) return res.status(404).json({ ok: false, msg: `${role} not found` });

    req.session.user = {
      role,
      id: role === 'Student' ? user.student_id : user.faculty_id,
      name: user.name || '',
      email: user.email || ''
    };
    return res.json({ ok: true, user: req.session.user });
  } catch (err) {
    console.error('login error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

app.post('/api/logout', (req, res) => {
  req.session.destroy(err => {
    if (err) return res.status(500).json({ ok: false, msg: 'Logout failed' });
    res.clearCookie('connect.sid');
    return res.json({ ok: true });
  });
});

// leave types (public)
app.get('/api/leave-types', async (req, res) => {
  try {
    const rows = await callProcRows('sp_get_leave_types', []);
    return res.json({ ok: true, data: rows });
  } catch (err) {
    console.error('leave-types error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

//
// Student endpoints -- require Student session
//
// get student's leaves (require logged-in Student with matching id)
app.get('/api/student/leaves', async (req, res) => {
  try {
    const sid = req.query.student_id ? Number(req.query.student_id) : null;
    if (!req.session.user || req.session.user.role !== 'Student') return res.status(401).json({ ok: false, msg: 'Login as Student required' });
    if (!sid || !Number.isInteger(sid) || sid !== req.session.user.id) return res.status(403).json({ ok: false, msg: 'Student id mismatch' });
    const rows = await callProcRows('sp_get_leaves_by_student', [sid]);
    return res.json({ ok: true, data: rows });
  } catch (err) {
    console.error('student leaves error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

// get student details (for the UI: require Student session and id match)
app.get('/api/student/:id', async (req, res) => {
  try {
    const sid = Number(req.params.id);
    if (!Number.isInteger(sid)) return res.status(400).json({ ok: false, msg: 'student id must be integer' });
    if (!req.session.user || req.session.user.role !== 'Student') return res.status(401).json({ ok: false, msg: 'Login as Student required' });
    if (sid !== req.session.user.id) return res.status(403).json({ ok: false, msg: 'Student id mismatch' });
    const rows = await callProcRows('sp_get_student_details', [sid]);
    if (!rows || !rows[0]) return res.status(404).json({ ok: false, msg: 'Student not found' });
    return res.json({ ok: true, data: rows[0] });
  } catch (err) {
    console.error('student detail error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

//
// Faculty endpoints -- require Faculty session
//
// get faculty leaves (require logged-in Faculty)
app.get('/api/faculty/leaves', async (req, res) => {
  try {
    if (!req.session.user || req.session.user.role !== 'Faculty') return res.status(401).json({ ok: false, msg: 'Login as Faculty required' });
    const fid = req.session.user.id;
    const rows = await callProcRows('sp_get_leaves_by_faculty', [fid]);
    return res.json({ ok: true, data: rows });
  } catch (err) {
    console.error('faculty leaves error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

// get faculty details (require Faculty session)
app.get('/api/faculty/:id', async (req, res) => {
  try {
    const fid = Number(req.params.id);
    if (!Number.isInteger(fid)) return res.status(400).json({ ok: false, msg: 'faculty id must be integer' });
    if (!req.session.user || req.session.user.role !== 'Faculty') return res.status(401).json({ ok: false, msg: 'Login as Faculty required' });
    if (fid !== req.session.user.id) return res.status(403).json({ ok: false, msg: 'Faculty id mismatch' });
    const rows = await callProcRows('sp_get_faculty_details', [fid]);
    if (!rows || !rows[0]) return res.status(404).json({ ok: false, msg: 'Faculty not found' });
    return res.json({ ok: true, data: rows[0] });
  } catch (err) {
    console.error('faculty detail error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

// Apply: only allow logged-in Student and require student_id matches session
app.post('/api/apply', async (req, res) => {
  try {
    if (!req.session.user || req.session.user.role !== 'Student') return res.status(401).json({ ok: false, msg: 'Login as Student required' });
    const { student_id, faculty_id, leave_type_id, start_date, end_date, reason } = req.body;
    if (!student_id || !faculty_id || !start_date || !end_date || !reason) return res.status(400).json({ ok: false, msg: 'Missing fields' });

    const sid = Number(student_id), fid = Number(faculty_id), ltid = leave_type_id ? Number(leave_type_id) : null;
    if (!Number.isInteger(sid) || sid !== req.session.user.id) return res.status(403).json({ ok: false, msg: 'Student id mismatch' });
    if (!Number.isInteger(fid)) return res.status(400).json({ ok: false, msg: 'faculty_id must be integer' });

    // date validation
    const today = new Date(); today.setHours(0,0,0,0);
    const sd = new Date(start_date); sd.setHours(0,0,0,0);
    const ed = new Date(end_date); ed.setHours(0,0,0,0);
    if (isNaN(sd) || isNaN(ed)) return res.status(400).json({ ok: false, msg: 'Invalid date format' });
    if (sd < today) return res.status(400).json({ ok: false, msg: 'Start date cannot be before today' });
    if (ed < sd) return res.status(400).json({ ok: false, msg: 'End date cannot be before start date' });

    const conn = await pool.getConnection();
    try {
      await conn.query('CALL sp_apply_leave_simple(?,?,?,?,?,?, @p_outmsg)', [sid, fid, ltid, start_date, end_date, reason]);
      const [rows] = await conn.query('SELECT @p_outmsg AS outmsg');
      const out = rows && rows[0] ? rows[0].outmsg : null;
      if (!out) return res.status(500).json({ ok: false, msg: 'Procedure returned no message' });
      if (out.startsWith('OK:')) return res.json({ ok: true, msg: out });
      return res.status(400).json({ ok: false, msg: out });
    } finally { conn.release(); }
  } catch (err) {
    console.error('apply error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

// Process (approve/reject) - only Faculty allowed (session used as processed_by)
app.post('/api/process', async (req, res) => {
  try {
    if (!req.session.user || req.session.user.role !== 'Faculty') return res.status(401).json({ ok: false, msg: 'Login as Faculty required' });
    const { leave_id, action } = req.body;
    if (!leave_id || !action) return res.status(400).json({ ok: false, msg: 'Missing params' });
    const lid = Number(leave_id);
    if (!Number.isInteger(lid)) return res.status(400).json({ ok: false, msg: 'leave_id must be integer' });

    const processed_by = req.session.user.id;
    const conn = await pool.getConnection();
    try {
      await conn.query('CALL sp_process_leave_simple(?,?,?, @p_outmsg)', [lid, action, processed_by]);
      const [rows] = await conn.query('SELECT @p_outmsg AS outmsg');
      const out = rows && rows[0] ? rows[0].outmsg : null;
      return res.json({ ok: true, msg: out });
    } finally { conn.release(); }
  } catch (err) {
    console.error('process error', err);
    return res.status(500).json({ ok: false, msg: 'Server error' });
  }
});

// serve UI
app.get('/', (req, res) => res.sendFile(path.join(__dirname, 'public', 'student_leave_management_final_persistent.html')));

app.listen(PORT, () => console.log(`Server running on http://localhost:${PORT}`));
