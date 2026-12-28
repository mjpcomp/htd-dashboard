'use strict';
// Step-up confirmation for bulk and sensitive actions that localauth.js does not list.
// Loaded after localauth.js. It uses the same session record: an action is refused unless the session
// confirmed with an authenticator code or passkey within the last session.stepup_minutes.
// When local sign-in is off there is no session on the request, so nothing is checked here.
module.exports = function install({ db, adminActions, now }) {
  const NAMES = ['removeDevices', 'backstageMany', 'setClientSettings', 'saveEnrollmentSettings', 'testEnrollmentWebhook'];

  const confirmed = (sid) => {
    const r = db.prepare(`SELECT s.stepup_until, l.totp_enabled FROM admin_sessions s
      LEFT JOIN local_auth l ON l.admin_id = s.admin_id WHERE s.id_hash = ?`).get(sid);
    return !!r && (!r.totp_enabled || r.stepup_until > now());
  };
  const record = (user, action, detail) => {
    try {
      db.prepare('INSERT INTO audit (at, user, device_id, action, detail, result) VALUES (?,?,?,?,?,?)')
        .run(now(), String(user || ''), '', action, String(detail || '').slice(0, 300), 'denied');
    } catch (e) { /* the audit table is not there */ }
  };

  for (const name of NAMES) {
    const orig = adminActions[name];
    if (typeof orig !== 'function') continue;
    adminActions[name] = async (i) => {
      if (i && i._session && !confirmed(i._session)) {
        record(i._user, 'stepup_required', name);
        return { success: false, code: 'stepup_required', error: 'Confirm with your authenticator code to continue.' };
      }
      return orig(i);
    };
  }
};
