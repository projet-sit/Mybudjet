const service = require('../services/enterpriseDocumentService');
const { success } = require('../utils/response');

function handle(fn, status = 200) {
  return async (req, res, next) => {
    try {
      return success(res, await fn(req), status);
    } catch (error) {
      return next(error);
    }
  };
}

module.exports = {
  getProfile: handle(async (req) => ({ profile: await service.getProfile(req.enterpriseProfileId || req.uid) })),
  saveProfile: handle(async (req) => ({ profile: await service.saveProfile(req.uid, req.body) })),
  list: handle(async (req) => ({ documents: await service.listDocuments(req.enterpriseProfileId, req.query) })),
  create: handle(async (req) => ({ document: await service.createDocument(req.enterpriseProfileId, req.body) }), 201),
  get: handle(async (req) => ({ document: await service.getDocument(req.enterpriseProfileId, req.params.id) })),
  updateDraft: handle(async (req) => ({ document: await service.updateDraft(req.enterpriseProfileId, req.params.id, req.body) })),
  send: handle(async (req) => ({ document: await service.sendDocument(req.enterpriseProfileId, req.params.id) })),
  payment: handle(async (req) => ({ document: await service.addPayment(req.enterpriseProfileId, req.params.id, req.body.amountXof) })),
  cancel: handle(async (req) => ({ document: await service.cancelDocument(req.enterpriseProfileId, req.params.id) })),
};
