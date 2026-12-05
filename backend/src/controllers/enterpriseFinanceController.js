const service = require('../services/enterpriseFinanceService');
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
  listAccounts: handle(async (req) => ({ accounts: await service.listAccounts(req.enterpriseProfileId) })),
  createAccount: handle(async (req) => ({ account: await service.createAccount(req.enterpriseProfileId, req.body) }), 201),
  updateAccount: handle(async (req) => ({
    account: await service.updateAccount(req.enterpriseProfileId, req.params.id, req.body),
  })),
  deleteAccount: handle(async (req) => service.deleteAccount(req.enterpriseProfileId, req.params.id)),
  listTransactions: handle(async (req) => service.listTransactions(req.enterpriseProfileId, req.query)),
  createTransaction: handle(async (req) => ({
    transaction: await service.createTransaction(req.enterpriseProfileId, req.body),
  }), 201),
  updateTransaction: handle(async (req) => ({
    transaction: await service.updateTransaction(req.enterpriseProfileId, req.params.id, req.body),
  })),
  deleteTransaction: handle(async (req) => service.deleteTransaction(req.enterpriseProfileId, req.params.id)),
  summary: handle(async (req) => service.summary(req.enterpriseProfileId)),
};
