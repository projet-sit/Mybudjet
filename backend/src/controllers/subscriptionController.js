const service = require('../services/subscriptionService');
const { success } = require('../utils/response');

function handle(fn) {
  return async (req, res, next) => {
    try {
      return success(res, await fn(req), 200);
    } catch (error) {
      return next(error);
    }
  };
}

module.exports = {
  listPlans: handle(async (req) => ({ plans: await service.listPlans() })),
  listActivePlans: handle(async (req) => ({ plans: await service.listActivePlans() })),
  getPlan: handle(async (req) => ({ plan: await service.getPlan(req.params.id) })),
  createSubscription: handle(async (req) => ({
    subscription: await service.createSubscription(req.uid, req.params.planId),
  }), 201),
  cancelSubscription: handle(async (req) => ({
    subscription: await service.cancelSubscription(req.uid),
  })),
};
