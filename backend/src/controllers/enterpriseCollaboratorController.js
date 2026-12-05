const service = require('../services/enterpriseCollaboratorService');
const { success } = require('../utils/response');
const ApiError = require('../utils/ApiError');

function handle(fn, status = 200) {
  return async (req, res, next) => {
    try { return success(res, await fn(req), status); }
    catch (error) { return next(error); }
  };
}

function id(req) {
  if (!/^[0-9a-f-]{36}$/i.test(String(req.params.id || ''))) throw ApiError.validation('Identifiant d’invitation invalide');
  return req.params.id;
}

module.exports = {
  list: handle(async (req) => ({ collaborators: await service.list(req.enterpriseProfileId) })),
  invite: handle(async (req) => ({ collaborator: await service.invite(req.enterpriseProfileId, req.uid, req.body || {}) }), 201),
  updatePermissions: handle(async (req) => ({ collaborator: await service.updatePermissions(req.enterpriseProfileId, id(req), req.body || {}) })),
  revoke: handle(async (req) => service.revoke(req.enterpriseProfileId, id(req))),
  myInvitations: handle(async (req) => ({ invitations: await service.myInvitations(req.uid) })),
  accept: handle(async (req) => ({ invitation: await service.respondToInvitation(req.uid, id(req), true) })),
  decline: handle(async (req) => ({ invitation: await service.respondToInvitation(req.uid, id(req), false) })),
};
