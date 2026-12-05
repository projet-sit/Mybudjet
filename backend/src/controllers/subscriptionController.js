const service = require('../services/subscriptionService');
const paymentService = require('../services/paymentService');
const { success } = require('../utils/response');

function handle(fn, statusCode = 200) {
  return async (req, res, next) => {
    try {
      return success(res, await fn(req), statusCode);
    } catch (error) {
      return next(error);
    }
  };
}

module.exports = {
  listPlans: handle(async () => ({ plans: await service.listPlans() })),
  listActivePlans: handle(async () => ({ plans: await service.listActivePlans() })),
  getPlan: handle(async (req) => ({ plan: await service.getPlan(req.params.id) })),
  getStatus: handle(async (req) => service.getStatus(req.uid)),
  createSubscription: handle(async (req) => {
    const checkout = await service.createSubscription(req.uid, req.params.planId, {
      returnUrl: req.body?.returnUrl,
      customerEmail: req.body?.customerEmail,
      customerName: req.body?.customerName,
    });
    return {
      payment: checkout.payment,
      checkoutUrl: checkout.checkoutUrl,
      plan: checkout.plan,
    };
  }, 201),
  cancelSubscription: handle(async (req) => ({
    subscription: await service.cancelSubscription(req.uid),
  })),
  listPayments: handle(async (req) => ({
    payments: await paymentService.listPayments(req.uid, { limit: req.query?.limit }),
  })),
  getPayment: handle(async (req) => ({
    payment: await paymentService.getPaymentStatus(req.uid, req.params.id),
  })),
};
