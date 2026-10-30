// Wraps an async route handler and forwards errors to Express.
// Returns a normal middleware function, never a Promise.
const asyncH = (fn) => (req, res, next) => {
  Promise.resolve(fn(req, res, next)).catch(next);
};
module.exports = asyncH;
module.exports.asyncH = asyncH;
module.exports.asyncHandler = asyncH;