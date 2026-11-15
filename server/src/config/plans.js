const DURATION_DAYS = 365;
const FREE_LIMIT = 4;
const MAX_CAP = 12;
const PLANS = {
  free:         { key: 'free',         name: 'Free',         amountPaise: 0,     baseMembers: 4, extraMembers: 0, maxMembers: 4,  rank: 0 },
  premium:      { key: 'premium',      name: 'Premium',      amountPaise: 19900, baseMembers: 4, extraMembers: 4, maxMembers: 8,  rank: 1 },
  premium_plus: { key: 'premium_plus', name: 'Premium Plus', amountPaise: 29900, baseMembers: 4, extraMembers: 8, maxMembers: 12, rank: 2 },
};
const isPaid = (k) => k === 'premium' || k === 'premium_plus';

// The plan that is actually in force right now. Expired or suspended paid plans fall back to free.
function activePlanKey(f, now = new Date()) {
  if (f && f.membershipSuspended) return 'free';
  if (f && isPaid(f.plan) && f.planExpiresAt && new Date(f.planExpiresAt) > now) return f.plan;
  return 'free';
}

// Suspended = free limit. Otherwise an admin capacity override wins, else the plan limit.
function memberLimit(f, now) {
  if (f && f.membershipSuspended) return FREE_LIMIT;
  const o = f ? Number(f.capacityOverride) : NaN;
  if (Number.isInteger(o) && o >= 1) return Math.min(o, MAX_CAP);
  return PLANS[activePlanKey(f, now)].maxMembers;
}

// Same rule as above, as a MongoDB expression, so /join can check it atomically.
function memberLimitExpr(now = new Date()) {
  const alive = { $gt: [{ $ifNull: ['$planExpiresAt', new Date(0)] }, now] };
  const byPlan = { $switch: { branches: [
    { case: { $and: [{ $eq: ['$plan', 'premium_plus'] }, alive] }, then: PLANS.premium_plus.maxMembers },
    { case: { $and: [{ $eq: ['$plan', 'premium'] }, alive] }, then: PLANS.premium.maxMembers },
  ], default: FREE_LIMIT } };
  return { $cond: [
    { $eq: [{ $ifNull: ['$membershipSuspended', false] }, true] }, FREE_LIMIT,
    { $cond: [{ $gte: [{ $ifNull: ['$capacityOverride', 0] }, 1] }, { $min: ['$capacityOverride', MAX_CAP] }, byPlan] },
  ] };
}

module.exports = { PLANS, DURATION_DAYS, FREE_LIMIT, MAX_CAP, isPaid, activePlanKey, memberLimit, memberLimitExpr };