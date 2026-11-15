const READ = ['dashboard.view', 'analytics.view', 'health.view', 'users.view', 'families.view',
  'location.view', 'alerts.view', 'notifications.view', 'support.view', 'app.view', 'membership.view'];
const ROLE_PERMS = {
  super_admin: ['*'],
  support_admin: [...READ, 'sos.view', 'sos.manage', 'users.manage', 'users.notify', 'alerts.manage', 'support.manage'],
  operations_admin: [...READ, 'families.manage', 'notifications.send', 'announcements.manage', 'app.manage'],
  readonly_admin: [...READ],
};
const ROLES = Object.keys(ROLE_PERMS);
const permissionsFor = (role) => ROLE_PERMS[role] || [];
const can = (role, perm) => { const p = permissionsFor(role); return p.includes('*') || p.includes(perm); };
module.exports = { ROLES, ROLE_PERMS, permissionsFor, can };