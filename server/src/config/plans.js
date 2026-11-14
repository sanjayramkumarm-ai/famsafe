const DURATION_DAYS = 365;
const FREE_LIMIT = 4;
const PLANS = {
  free:         { key: 'free',         name: 'Free',         amountPaise: 0,     baseMembers: 4, extraMembers: 0, maxMembers: 4,  rank: 0 },
  premium:      { key: 'premium',      name: 'Premium',      amountPaise: 19900, baseMembers: 4, extraMembers: 4, maxMembers: 8,  rank: 1 },
  premium_plus: { key: 'premium_plus', name: 'Premium Plus', amountPaise: 29900, baseMembers: 4, extraMembers: 8, maxMembers: 12, rank: 2 },
};
const isPaid = (k) => k === 'premium' || k === 'premium_plus';

// The plan that is actually in force right now. Expired paid plans fall back to free.
function activePlanKey(f, now = new Date()) {
  if (f && isPaid(f.plan) && f.planExpiresAt && new Date(f.planExpiresAt) > now) return f.plan;
  return 'free';
}
const memberLimit = (f, now) => PLANS[activePlanKey(f, now)].maxMembers;

// Same rule as above, as a MongoDB expression, so /join can check it atomically.
function memberLimitExpr(now = new Date()) {
  const alive = { $gt: [{ $ifNull: ['$planExpiresAt', new Date(0)] }, now] };
  return { $switch: { branches: [
    { case: { $and: [{ $eq: ['$plan', 'premium_plus'] }, alive] }, then: PLANS.premium_plus.maxMembers },
    { case: { $and: [{ $eq: ['$plan', 'premium'] }, alive] }, then: PLANS.premium.maxMembers },
  ], default: FREE_LIMIT } };
}

module.exports = { PLANS, DURATION_DAYS, FREE_LIMIT, isPaid, activePlanKey, memberLimit, memberLimitExpr };