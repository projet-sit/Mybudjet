const express = require('express');
const controller = require('../controllers/enterpriseCollaboratorController');
const { authenticate } = require('../middlewares/authenticate');
const { loadEnterpriseAccess, requirePermission } = require('../middlewares/enterpriseAccess');

const router = express.Router();
router.use(authenticate);

router.get('/invitations', controller.myInvitations);
router.post('/invitations/:id/accept', controller.accept);
router.post('/invitations/:id/decline', controller.decline);

router.use('/collaborators', loadEnterpriseAccess, requirePermission('manageUsers'));
router.get('/collaborators', controller.list);
router.post('/collaborators', controller.invite);
router.patch('/collaborators/:id/permissions', controller.updatePermissions);
router.delete('/collaborators/:id', controller.revoke);

module.exports = router;
