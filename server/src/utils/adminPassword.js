function passwordProblem(pw) {
  if (typeof pw !== 'string' || !pw) return 'Password is required';
  if (pw.length < 12) return 'Password must be at least 12 characters';
  if (pw.length > 128) return 'Password must be 128 characters or fewer';
  return null;
}
module.exports = { passwordProblem };