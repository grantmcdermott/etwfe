# With cgroup = "never", each cohort's reference period is its last observed
# pre-treatment period, even if g - 1 is not in the data (e.g. biennial panels)

set.seed(123)
tol = 1e-6

u = data.frame(id = 1:200, g = rep(c(0, 2004, 2008, 2009), each = 50))
dat = merge(u, data.frame(t = seq(2000, 2012, by = 2)))
dat = dat[!(dat$g == 2008 & dat$t == 2006), ] # cohort-specific gap
dat$post = dat$g > 0 & dat$t >= dat$g
dat$y = with(dat, id / 100 + 0.1 * (t - 2000) + post * (1 + 0.5 * (t - g)) + rnorm(nrow(dat)))
dat$w = dat$post * (1 + dat$id %% 3)

# Benchmark: 2x2 DiDs against the last observed pre-treatment period
ybar = with(dat, tapply(y, list(g, t), mean))
did_gt = function(g, t) {
  b = max(dat$t[dat$g == g & dat$t < g])
  g = as.character(g); t = as.character(t); b = as.character(b)
  (ybar[g, t] - ybar[g, b]) - (ybar["0", t] - ybar["0", b])
}
trt = dat[dat$g > 0, ]
trt$did = mapply(did_gt, trt$g, trt$t)
trt$event = trt$t - trt$g

m = etwfe(y ~ 1, tvar = t, gvar = g, data = dat, vcov = ~id, cgroup = "never")
expect_equal(emfx(m, vcov = FALSE)$estimate, mean(trt$did[trt$post]), tolerance = tol)
ev = emfx(m, "event", vcov = FALSE)
expect_equal(ev$estimate, as.numeric(tapply(trt$did, trt$event, mean)), tolerance = tol)

# Non-binary treatment: a noise-free outcome recovers the slope exactly
dat$y0 = with(dat, id / 100 + 0.1 * (t - 2000) + 0.3 * w)
mw = etwfe(y0 ~ 1, tvar = t, gvar = g, ivar = id, wvar = w, data = dat, cgroup = "never")
expect_equal(emfx(mw, vcov = FALSE)$estimate, 0.3, tolerance = tol)
evw = emfx(mw, "event", wlevels = "slope", vcov = FALSE)
expect_equal(evw$estimate, 0.3 * (evw$event >= 0), tolerance = tol)

# ... and the leads are zero in the reference periods (2002 and 2008)
mw2 = etwfe(y ~ 1, tvar = t, gvar = g, ivar = id, wvar = w, data = dat, cgroup = "never")
evw2 = emfx(mw2, "event", vcov = FALSE)
expect_equal(evw2$estimate[evw2$event %in% c(-2, -1)], c(0, 0), tolerance = tol)
