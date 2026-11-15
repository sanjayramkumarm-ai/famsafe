const router = require('express').Router();
const { requestId, originGuard } = require('../middleware/adminAuth');

router.use(requestId);
router.use((req, res, next) => { res.setHeader('Cache-Control', 'no-store'); next(); });
router.use(originGuard);

router.use('/auth', require('./admin.auth.routes'));
router.use('/', require('./admin.data.routes'));
router.use('/', require('./admin.manage.routes'));
router.use('/', require('./admin.insights.routes'));
router.use('/', require('./admin.content.routes'));
router.use('/', require('./admin.support.routes'));
router.use('/', require('./admin.notify.routes'));
router.use('/', require('./admin.membership.routes'));

module.exports = router;