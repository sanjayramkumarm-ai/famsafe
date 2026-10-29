const asyncH = (fn) => (req, res, next) =>
  Promise.resolve(fn(req, res, next)).catch(next);
module.exports = asyncH;
module.exports.asyncH = asyncH;
module.exports.asyncHandler = asyncH;
module.exports.default = asyncH;