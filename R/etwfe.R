#' Extended two-way fixed effects
#'
#' @md
#' @description
#' Estimates an "extended" two-way fixed effects regression, with fully
#' saturated interaction effects _a la_ Wooldridge (2023, 2025, 2026). At its
#' heart, `etwfe` is a convenience function that automates a number of tedious
#' and error prone preparation steps involving both the data and model formulae.
#' Computation is passed on to the \code{\link[fixest]{feols}} (linear) /
#' \code{\link[fixest]{feglm}} (nonlinear) / [fixest::fenegbin()] (negative
#' binomial) functions from the **fixest** package. `etwfe` should be paired
#' with its companion [`emfx`] function.
#'
#' @param fml A two-side formula representing the outcome (lhs) and any control
#'   variables (rhs), e.g. `y ~ x1 + x2`. If no controls are required, the rhs
#'   must take the value of 0 or 1, e.g. `y ~ 0`.
#' @param tvar Time variable. Can be a string (e.g., "year") or an expression
#'   (e.g., year).
#' @param gvar Group variable. Can be either a string (e.g., "first_treated")
#'   or an expression (e.g., first_treated). In a staggered treatment setting,
#'   the group variable typically denotes treatment cohort.
#' @param data The data frame that you want to run ETWFE on.
#' @param ivar Optional index variable. Can be a string (e.g., "country") or an
#'   expression (e.g., country). Leaving as NULL (the default) will result in
#'   group-level fixed effects being used, which is more efficient and
#'   necessary for nonlinear models (see `family` argument below). For binary
#'   treatments in balanced panels, group-level and unit-level fixed effects
#'   yield identical treatment effect estimates (Wooldridge, 2025). However,
#'   you may still want to cluster your standard errors by your index variable
#'   through the `vcov` argument. See Examples below. Note that `ivar` is
#'   _required_ for non-binary treatments (see `wvar` below), since the
#'   equivalence no longer holds.
#' @param wvar Optional non-binary treatment variable, e.g. a treatment
#'   intensity or dose. Can be a string (e.g., "n_stores") or an expression
#'   (e.g., n_stores). If specified, `etwfe` estimates heterogeneous slopes on
#'   `wvar` for each cohort-period combination, and the downstream [`emfx`]
#'   function aggregates these slopes (i.e., the marginal effect of a one-unit
#'   change in `wvar`) rather than binary ATTs. `gvar` should still denote the
#'   first treatment period. Requires a linear model (`family = NULL`) and a
#'   non-NULL `ivar`. See the "Non-binary treatments" section below.
#' @param xvar Optional interacted categorical covariate for estimating
#'   heterogeneous treatment effects. Enables recovery of the marginal
#'   treatment effect for distinct levels of `xvar`, e.g. "child", "teenager",
#'   or "adult". Note that the "x" prefix in "xvar" represents a covariate that
#'   is *interacted* with treatment, as opposed to a regular control variable.
#' @param tref Optional reference value for `tvar`. Defaults to its minimum
#'   value (i.e., the first time period observed in the dataset).
#' @param gref Optional reference value for `gvar`. You shouldn't need to
#'   provide this if your `gvar` variable is well specified. But providing an
#'   explicit reference value can be useful/necessary if the desired control
#'   group takes an unusual value.
#' @param cgroup What control group do you wish to use for estimating treatment
#'   effects. Either "notyet" treated (the default) or "never" treated.
#'   With "never", the reference period of each cohort is the last one observed
#'   before treatment.
#' @param fe What category of fixed effects should be used? One of either `"vs"`
#'   (varying slopes), `"feo"` (fixed effects only), or `"none"` (no fixed
#'   effects whatsoever). If left as `NULL` (i.e., no explicit choice) then
#'   will default to `"vs"` for linear/Gaussian models, since this is the most
#'   efficient estimation option and further limits the number of "nuisance"
#'   parameters in the return model object. However, for non-Gaussian families
#'   will default to `"none"`, since the downstream [`emfx`] function cannot
#'   compute standard errors for these models in the presence of fixed-effects.
#'   (See: https://github.com/vincentarelbundock/marginaleffects/issues/1487)
#'   Please note that the primary treatment parameters of interest should
#'   remain unchanged regardless of `fe` argument choice. Also note that `"vs"`
#'   is not available for `family = "negbin"`.
#' @param family Which [`family`] to use for the estimation. Defaults to NULL,
#'   in which case [`fixest::feols`] is used. `"negbin"` estimates a negative
#'   binomial model with [`fixest::fenegbin`], which estimates the dispersion
#'   parameter (theta) jointly with the other coefficients. This option does
#'   not support `weights` or `fe = "vs"`, and labels the treatment
#'   coefficients with a helper cohort variable named after `gvar` (e.g.,
#'   `.Dtreat:.first_treated::2004:year::2004`). All other entries are passed
#'   to [`fixest::feglm`], so that valid entries include strings like "logit"
#'   and "poisson", or family objects like `poisson()` and
#'   `MASS::negative.binomial(theta = 1)` (for a known theta). Note that if a
#'   non-NULL family entry is detected, `ivar` will automatically be set to
#'   NULL.
#' @param trend Logical. Include cohort-specific linear time trends? Defaults to
#'   `FALSE`. Useful when parallel trends is in doubt (Wooldridge, 2025, 2026).
#'   Requires a numeric `tvar` and at least two pre-treatment periods for each
#'   treated cohort. Not available with `cgroup = "never"` (since
#'   cohort-specific trends and a full set of pre-treatment effects cannot both
#'   be identified). The trends enter the model as regular
#'   coefficients---rather than absorbed fixed-effect slopes---so that they can
#'   be inspected and jointly tested with [pretrends()].
#' @param ... Additional arguments passed to [`fixest::feols`] (or
#'   [`fixest::feglm`] / [`fixest::fenegbin`]). The most common example would be a `vcov` argument.
#'   Note that incomplete cases are dropped before any controls (or `xvar`)
#'   are demeaned, but only for variables in `fml`, the `gvar`, `tvar`,
#'   `ivar` and `xvar` arguments, and one-sided formula `weights` (e.g.,
#'   `weights = ~pop`). Other sample restrictions passed here (e.g., `subset`,
#'   or vector `weights` with missing values) are applied by `feols` after
#'   demeaning, so you should remove the affected rows from `data` beforehand.
#' @return A \code{\link[fixest]{fixest}} object with fully saturated
#' interaction effects, and a few additional attributes used for
#' post-estimation in `emfx`.
#'
#' @importFrom fixest demean feols feglm fenegbin i
#' @importFrom stats complete.cases reformulate setNames
#' @importFrom Formula as.Formula
#'
#' @section Heterogeneous treatment effects:
#'
#'   Specifying `etwfe(..., xvar = <xvar>)` will generate interaction effects
#'   for all levels of `<xvar>` as part of the main regression model. The
#'   reason that this is useful (as opposed to a regular, non-interacted
#'   covariate in the formula RHS) is that it allows us to estimate
#'   heterogeneous treatment effects as part of the larger ETWFE framework.
#'   Specifically, we can recover heterogeneous treatment effects for each
#'   level of `<xvar>` by passing the resulting `etwfe` model object on to
#'   `emfx()`.
#'
#'   For example, imagine that we have a categorical variable called "age" in
#'   our dataset, with two distinct levels "adult" and "child". Running
#'   `emfx(etwfe(..., xvar = age))` will tell us how the efficacy of treatment
#'   varies across adults and children. We can then also leverage the in-built
#'   hypothesis testing infrastructure of `marginaleffects` to test whether
#'   the treatment effect is statistically different across these two age
#'   groups; see Examples below. Note the same principles carry over to
#'   categorical variables with multiple levels, or even continuous variables
#'   (although continuous variables are not as well supported yet).
#'
#' @section Non-binary treatments:
#'
#'   Following Wooldridge (2026), we can specify a non-binary treatment variable
#'   with `etwfe(..., wvar = <wvar>)`. This treatment can be continuous (e.g., a
#'   dollar amount), a count (e.g., number of stores), or discrete, and may vary
#'   over time after the initial treatment period.
#' 
#'   Each cohort-period cell gets its own slope on `wvar`, and `emfx` aggregates
#'   these slopes along the usual dimensions (e.g., `type = "event"`). With the
#'   `"never"` treated control group, the pre-treatment periods enter as binary
#'   cohort-period indicators---since treatment levels are zero before
#'   treatment---while the post-treatment periods enter as slopes on `wvar`.
#'   The pre-treatment estimates thus test for pre-trends in levels, and
#'   `emfx(..., type = "event")` reports the post-treatment effects at the
#'   observed treatment level by default, so that both sides of the event study
#'   are on the same scale.
#'
#'   Beyond the usual no anticipation and parallel trends assumptions,
#'   identification requires a "limited selection" assumption: i.e., the
#'   expected gain from treatment may vary by cohort (and covariates), but must
#'   not otherwise depend on the level of treatment that a unit receives.
#'
#'   **NB.** Compared with the binary case, non-binary `etwfe` estimation
#'   imposes two additional practical constraints. First, it requires
#'   unit-level fixed effects, i.e. a non-NULL `ivar` (and `fe != "none"`).
#'   This is because the treatment intensity (dose) can vary across units within
#'   a cohort (`gvar`), so cohort-level fixed effects would yield inconsistent
#'   estimates. In other
#'   words, we need `ivar` to absorb unit heterogeneity that is potentially
#'   correlated with the treatment dose. Second, non-binary treatments are
#'   currently only supported for linear models (i.e., `family = NULL`).
#'
#' @section Performance:
#'
#'   Both `etwfe` and `emfx` should be fast, even for large datasets. In
#'   particular, as of **etwfe** v0.7.0, `emfx` is orders of magnitude faster
#'   than it used to be, because it now computes standard errors using exact
#'   analytic Jacobians. (Earlier versions relied on a numerical delta method,
#'   which required estimating two prediction models for *each* coefficient in
#'   the model.)
#'
#' @references
#' Wooldridge, Jeffrey M. (2025). \cite{Two-way fixed effects, the two-way
#' Mundlak regression, and difference-in-differences estimators}.
#' Empirical Economics, 69, 2545-2587. Available:
#' https://doi.org/10.1007/s00181-025-02807-z
#'
#' Wooldridge, Jeffrey M. (2023). \cite{Simple Approaches to Nonlinear
#' Difference-in-Differences with Panel Data}. The Econometrics Journal,
#' 26(3), C31-C66. Available: https://doi.org/10.1093/ectj/utad016
#'
#' Wooldridge, Jeffrey M. (2026). \cite{A Heterogeneous Slopes Approach to
#' Difference-in-Differences with Non-Binary Treatments}. Working paper.
#' Available: https://doi.org/10.2139/ssrn.7530698
#' @seealso [fixest::feols()], [fixest::feglm()], [fixest::fenegbin()] which
#' power the underlying estimation routines. [`emfx`] is a companion function
#' that handles post-estimation aggregation to extract quantities of interest.
#' @examples
#' # We'll use the base_stagg dataset from the fixest package, which simulates a
#' # staggered treatment rollout across 100 units over 10 years. Never-treated
#' # units have `year_treated = 10000`.
#' data("base_stagg", package = "fixest")
#'
#' #
#' # Basic example
#' #
#'
#' # The basic ETWFE workflow involves two consecutive function calls:
#' # 1) `etwfe` and 2) `emfx`
#'
#' # 1) `etwfe`: Estimate a regression model with saturated interaction terms.
#' mod = etwfe(
#'   fml  = y ~ x1,       # outcome ~ controls (use 0 or 1 if none)
#'   tvar = year,         # time variable
#'   gvar = year_treated, # group variable
#'   data = base_stagg,   # dataset
#'   vcov = ~id           # vcov adjustment (here: clustered by unit)
#'   )
#'
#' # mod ## A fixest model object with fully saturated interaction effects.
#'
#' # 2) `emfx`: Recover the treatment effects of interest.
#'
#' (mod_es = emfx(mod, type = "event")) # dynamic ATE a la an event study
#'
#' # Etc. Other aggregation type options are "simple" (the default), "group"
#' # and "calendar"
#'
#' # To visualize results, use the native plot method (see `?plot.emfx`)
#' plot(mod_es)
#'
#' # Aside: With R >= 4.1.0, you can also chain the whole workflow together with
#' # the native pipe, e.g.:
#' # etwfe(
#' #   fml  = y ~ x1,
#' #   tvar = year,
#' #   gvar = year_treated,
#' #   data = base_stagg,
#' #   vcov = ~id
#' #   ) |>
#' #   emfx(type = "event") |>
#' #   plot()
#'
#' # Notice that we don't get any pre-treatment effects with the default
#' # "notyet" treated control group. Switch to the "never" treated control
#' # group if you want this.
#' mod_never = etwfe(
#'   y ~ x1, tvar = year, gvar = year_treated, data = base_stagg,
#'   vcov = ~id,
#'   cgroup = "never"    ## <= use never treated group as control
#'   )
#' plot(emfx(mod_never, "event"))
#'
#' #
#' # Heterogeneous treatment effects
#' #
#'
#' # Example where we estimate heterogeneous treatment effects for two
#' # (arbitrary) groups of units.
#'
#' base_stagg$grp = base_stagg$id > 50
#'
#' hmod = etwfe(
#'   y ~ x1, tvar = year, gvar = year_treated, data = base_stagg,
#'   vcov = ~id,
#'   xvar = grp           ## <= het. TEs by grp
#'   )
#'
#' # Heterogeneous ATEs (could also specify "event", etc.)
#'
#' emfx(hmod)
#'
#' # To test whether the ATEs across these two groups are statistically
#' # different, simply pass an appropriate "hypothesis" argument.
#'
#' emfx(hmod, hypothesis = "b1 = b2")
#'
#' plot(emfx(hmod))
#'
#' #
#' # Nonlinear model (distribution / link) families
#' #
#'
#' # Poisson example (using a transformed, strictly positive outcome)
#'
#' base_stagg$y_exp = exp(base_stagg$y / 10)
#'
#' pmod = etwfe(
#'   y_exp ~ x1, tvar = year, gvar = year_treated, data = base_stagg,
#'   vcov = ~id,
#'   family = "poisson"   ## <= family arg for nonlinear options
#'   )
#' emfx(pmod, "event")
#'
#' #
#' # Non-binary treatments
#' #
#'
#' # Walmart store openings and county retail employment, where the treatment
#' # is the number of Walmart stores in a county. Note that `ivar` is required.
#' data("walmart", package = "etwfe")
#'
#' wmod = etwfe(
#'   log_retail_emp ~ 0, tvar = year, gvar = cohort, data = walmart,
#'   ivar = fips, vcov = ~fips,
#'   wvar = n_open        ## <= non-binary treatment
#'   )
#' emfx(wmod)             ## effect of each additional store
#'
#' # Effects at specific treatment levels (relative to no treatment)
#' plot(emfx(wmod, "event", wlevels = 1:3))
#'
#' @export
etwfe = function(
  fml = NULL,
  tvar = NULL,
  gvar = NULL,
  data = NULL,
  ivar = NULL,
  wvar = NULL,
  xvar = NULL,
  tref = NULL,
  gref = NULL,
  cgroup = c("notyet", "never"),
  fe = NULL,
  family = NULL,
  trend = FALSE,
  ...
) {
  cgroup = match.arg(cgroup)
  if (is.null(fe)) {
    fam = if (is.list(family)) family$family else family
    fe = if (is.null(fam) || identical(fam, "gaussian")) "vs" else "none"
  }
  fe = match.arg(fe, c("vs", "feo", "none"))
  negbin = identical(family, "negbin")
  rhs = ctrls = vs = ref_string = xvar_dm_df = ctrls_fml_vars = xvar_fml_vars = NULL
  gref_min_flag = FALSE

  if (is.null(fml)) {
    stop("A non-NULL `fml` argument is required.\n")
  }
  if (is.null(data)) {
    stop("A non-NULL `data` argument is required.\n")
  }
  data = as.data.frame(data)

  ## NSE ----
  nl = as.list(seq_along(data))
  names(nl) = names(data)
  tvar = eval(substitute(tvar), nl, parent.frame())
  if (is.numeric(tvar)) {
    tvar = names(data)[tvar]
  }
  gvar = eval(substitute(gvar), nl, parent.frame())
  if (is.numeric(gvar)) {
    gvar = names(data)[gvar]
  }
  ivar = eval(substitute(ivar), nl, parent.frame())
  if (is.numeric(ivar)) {
    ivar = names(data)[ivar]
  }
  xvar = eval(substitute(xvar), nl, parent.frame())
  if (is.numeric(xvar)) {
    xvar = names(data)[xvar]
  }
  wvar = eval(substitute(wvar), nl, parent.frame())
  if (is.numeric(wvar)) {
    wvar = names(data)[wvar]
  }

  if (is.null(gvar)) {
    stop("A non-NULL `gvar` argument is required.\n")
  }
  if (is.null(tvar)) {
    stop("A non-NULL `tvar` argument is required.\n")
  }
  if (!is.null(wvar)) {
    if (length(wvar) != 1 || !is.numeric(data[[wvar]])) {
      stop("`wvar` must be a single numeric variable.\n")
    }
    if (!is.null(family)) {
      stop("Non-binary treatments (`wvar`) are only supported for linear models, i.e. `family = NULL`.\n")
    }
    if (is.null(ivar) || fe == "none") {
      stop(
        "Non-binary treatments (`wvar`) require unit-level fixed effects via `ivar` ",
        "(and `fe` other than \"none\"). ",
        "Unlike the binary case, cohort-level fixed effects do not absorb unit ",
        "heterogeneity that is correlated with the treatment level.\n"
      )
    }
  }
  if (isTRUE(trend) && !is.numeric(data[[tvar]])) {
    stop("`trend = TRUE` requires a numeric `tvar`.\n")
  }
  if (isTRUE(trend) && cgroup == "never") {
    stop(
      "`trend = TRUE` is not supported with `cgroup = \"never\"`, since ",
      "cohort-specific trends and a full set of pre-treatment effects cannot ",
      "both be identified.\n"
    )
  }
  if (negbin && fe == "vs") {
    stop("`fe = \"vs\"` is not supported with `family = \"negbin\"`.\n")
  }
  if (negbin && !is.null(list(...)[["weights"]])) {
    stop(
      "`weights` are not supported with `family = \"negbin\"`, since ",
      "`fixest::fenegbin()` ignores them.\n"
    )
  }
  if (!is.null(family)) {
    ivar = NULL
  }

  if ("group" %in% c(xvar, gvar, tvar, ivar, wvar)) {
    stop(
      "A variable called 'group' was detected in your model formula.",
      "This is a reserved name within etwfe.",
      "Please rename the 'group' column in your dataset, or use a different variable (a copy of 'group' is fine)."
    )
  }

  fml_paste = paste(fml)
  lhs = fml_paste[2]
  ctrls = fml_paste[3]

  if ("group" %in% c(xvar, gvar, tvar, ivar, wvar, lhs, ctrls)) {
    stop(
      "A variable called 'group' was detected in your model formula.",
      "This is a reserved name within etwfe.",
      "Please rename the 'group' column in your dataset, or use a different variable (a copy of 'group' is fine)."
    )
  }

  if (length(ctrls) == 0) {
    ctrls = NULL
  } else if (ctrls %in% c("0", "1")) {
    ctrls = NULL
  } else {
    ctrls_dm = unique(paste0(strsplit(ctrls, " \\+ | \\* | \\: ")[[1]], "_dm"))
    if (fe == "vs") {
      vs = paste0("[", gsub(" \\+", ",", ctrls), "]") ## For varying slopes later
    }
  }

  ## Drop incomplete cases up front, so that demeaning (and emfx() later) use
  ## the same rows as the estimation sample (#91)
  wts = list(...)[["weights"]]
  wts = if (inherits(wts, "formula")) all.vars(wts)
  cc_vars = intersect(c(all.vars(fml), gvar, tvar, ivar, xvar, wvar, wts), names(data))
  data = data[complete.cases(data[cc_vars]), , drop = FALSE]

  ug = unique(data[[gvar]])
  ug = ug[!is.na(ug)]
  ut = unique(data[[tvar]])
  ut = ut[!is.na(ut)]

  ## Codes outside the observed range of tvar are candidate never-treated sentinels (e.g. 0,
  ## 10000, Inf), but can also be real cohorts treated before/after the panel. Assume the
  ## candidate farthest from the panel is the never-treated group.
  g_out = ug[ug < min(ut) | ug > max(ut)]
  never_code = NULL
  if (length(g_out)) {
    never_code = g_out[which.max(pmax(min(ut) - g_out, g_out - max(ut)))]
  }

  if (is.null(gref)) {
    gref = never_code
    if (length(g_out) > 1) {
      warning(
        "Multiple values of `",
        gvar,
        "` lie outside the observed range of `",
        tvar,
        "` (",
        min(ut),
        "-",
        max(ut),
        "): ",
        paste(sort(g_out), collapse = ", "),
        ". Assuming ",
        gref,
        " (the farthest from the panel) is the never-treated reference group. ",
        "Supply `gref` explicitly to override.\n"
      )
    }
    if (is.null(gref) && cgroup == "notyet") {
      gref = max(ug)
    }
    if (is.null(gref)) {
      stop(
        "The '",
        cgroup,
        "' control group for ",
        gvar,
        " could not be identified. You can provide a bespoke group reference level via the `gref` argument.\n"
      )
    }
    if (gref < min(ut)) gref_min_flag = TRUE
  } else {
    # Sanity check proposed gref level
    if (!(gref %in% ug)) {
      stop("Proposed reference level ", gref, " not found in ", gvar, ".\n")
    }
    if (gref < min(ut)) gref_min_flag = TRUE
  }

  ## Warn about cohorts treated at or before their earliest observed period (skipping
  ## gref, the assumed never-treated code, and onsets beyond the panel)
  ug_in = setdiff(ug[ug <= max(ut)], c(gref, never_code))
  if (length(ug_in)) {
    no_pre = setdiff(ug_in, data[[gvar]][data[[tvar]] < data[[gvar]]])
    if (length(no_pre)) {
      warning(
        "Cohort(s) ",
        paste(no_pre, collapse = ", "),
        " of `",
        gvar,
        "` have no pre-treatment observations. Their estimated effects are not identified from ",
        "within-cohort variation and are included in any aggregated ATT (e.g. ",
        "`emfx(type = \"simple\")`) regardless. Consider excluding them from `data` if this is ",
        "not intended.\n"
      )
    }
  }
  ## A cohort trend needs two pre-treatment periods; otherwise it is collinear
  ## with (and silently displaces) one of the cohort's treatment effects
  if (isTRUE(trend) && length(ug_in)) {
    pre = data[data[[tvar]] < data[[gvar]], , drop = FALSE]
    n_pre = vapply(ug_in, function(g) length(unique(pre[[tvar]][pre[[gvar]] == g])), 1L)
    if (any(n_pre < 2)) {
      stop(
        "`trend = TRUE` requires at least two pre-treatment periods for each ",
        "treated cohort, but cohort(s) ",
        paste(ug_in[n_pre < 2], collapse = ", "),
        " of `",
        gvar,
        "` have fewer. Consider excluding them from `data`.\n"
      )
    }
  }

  ref_string = paste0(", ref = ", gref)

  if (is.null(tref)) {
    tref = min(data[[tvar]], na.rm = TRUE)
  } else if (!(tref %in% unique(data[[tvar]]))) {
    stop("Proposed reference level ", tref, " not found in ", tvar, ".\n")
  }
  if (length(tref) > 1) {
    tref = min(tref, na.rm = TRUE) ## placeholder. could do something a bit smarter here like bin post periods.
    ## also: what about NA vals?
  }

  if (cgroup == "notyet") {
    ref_string = paste0(ref_string, ", ref2 = ", tref)
    data[[".Dtreat"]] = data[[tvar]] >= data[[gvar]] & data[[gvar]] != gref
    if (!gref_min_flag) {
      data[[".Dtreat"]] = ifelse(data[[tvar]] < gref, data[[".Dtreat"]], NA)
    } else {
      data[[".Dtreat"]] = ifelse(data[[tvar]] > gref, data[[".Dtreat"]], NA)
    }
  } else {
    ## Placeholder .Dtreat for never treated group
    # data[[".Dtreat"]] = TRUE
    ## Force reference period to be the last one before treatment if cgroup ==
    ## "never". This isn't necessarily g - 1, e.g. for biennial data.
    tbase = data[[gvar]] - 1L
    pre = data[[tvar]] < data[[gvar]] & data[[gvar]] != gref
    for (g in unique(data[[gvar]][pre])) {
      in_g = data[[gvar]] == g
      tbase[in_g] = max(data[[tvar]][in_g & pre])
    }
    data[[".Dtreat"]] = data[[tvar]] != tbase
    if (!is.null(wvar)) {
      ## Binary pre-treatment (leads) and dose-scaled post-treatment (lags) cells
      data[[".Dpre"]] = pre & data[[".Dtreat"]]
      data[[".Dpost"]] = data[[tvar]] >= data[[gvar]] & data[[gvar]] != gref
    }
  }
  ## fenegbin() can't drop collinear regressors, so keep untreated rows out of
  ## the treatment cells by mapping them to the reference cohort in a helper
  ## column (a single i() term, since several i() terms break predict())
  gcell = gvar
  if (negbin) {
    gcell = paste0(".", gvar)
    if (gcell %in% names(data)) {
      stop("`", gcell, "` is reserved for negative binomial models; please rename it.\n")
    }
    data[[gcell]] = ifelse(data[[".Dtreat"]], data[[gvar]], gref)
  }
  ## Treatment term, assembled below once we know which (demeaned) covariates
  ## are nested within the treatment cells. Other terms accumulate in rhs.
  tterm = paste0(
    ".Dtreat : ",
    if (!is.null(wvar)) paste0(wvar, " : "),
    "i(", gcell, ", i.", tvar, ref_string, ")"
  )
  nest = NULL
  rhs = ""

  ## Demean and interact controls ----
  if (!is.null(ctrls)) {
    dm_fml = reformulate(gvar, response = ctrls)
    ctrls_dm_df = demean(dm_fml, data = data, as.matrix = FALSE)
    ctrls_dm_df = setNames(ctrls_dm_df, ctrls_dm)
    data = cbind(data, ctrls_dm_df)

    if (length(ctrls_dm) > 1) {
      ctrls_fml_vars = paste("(", paste(ctrls_dm, collapse = " + "), ")")
    } else {
      ctrls_fml_vars = paste(ctrls_dm)
    }
    nest = ctrls_dm

    if (fe != "vs") {
      ictrls = strsplit(ctrls, split = " \\+ ")[[1]]
      ictrls = paste(
        c(
          ctrls,
          paste(
            paste0("i(", gvar, ", ", ictrls, ", ref = ", gref, ")"),
            collapse = " + "
          ),
          paste(
            paste0("i(", tvar, ", ", ictrls, ", ref = ", tref, ")"),
            collapse = " + "
          )
        ),
        collapse = " + "
      )
      rhs = paste(rhs, "+", ictrls)
    }
  }

  ## Demean the interacted covariate (for heterogeneous ATEs) ----
  if (!is.null(xvar)) {
    # Demean within cohort-time groups
    data[[".cohort_time"]] = interaction(
      data[[gvar]],
      data[[tvar]],
      drop = TRUE
    )

    # Demean within cohort-time groups using ALL observations
    # This ensures demeaned values are invariant to factor reference levels
    xvar_dm_fml = reformulate(".cohort_time", response = xvar)
    xvar_dm_df = demean(
      xvar_dm_fml,
      data = data,
      # No weights restriction; all observations participate to preserve symmetry (#73)
      as.matrix = FALSE
    )
    if (length(xvar) == ncol(xvar_dm_df)) {
      xvar_dm_df = setNames(xvar_dm_df, paste0(xvar, "_dm")) # give a name
      xvar_fml_vars = paste0(xvar, "_dm")
    } else {
      names(xvar_dm_df) = paste0(names(xvar_dm_df), "_dm") # give a name
      xvar_fml_vars = paste0("(", paste(names(xvar_dm_df), collapse = "+"), ")")
    }
    data = cbind(data, xvar_dm_df)

    nest = c(nest, names(xvar_dm_df))
    rhs = paste0(rhs, " +  i(", tvar, ", ", xvar_fml_vars, ", ref = ", tref, ")")
  }

  ## Assemble the treatment term ----
  if (cgroup == "never" && !is.null(wvar)) {
    # Spell out the nested interactions, since `(a + b):i(...) / x` drops them
    mult = c(".Dpre", paste0(".Dpost:", wvar))
    if (length(nest)) mult = c(mult, outer(mult, nest, paste, sep = ":"))
    tterm = paste0(
      "(", paste(mult, collapse = " + "), "):i(", gvar, ", i.", tvar, ref_string, ")"
    )
  } else if (length(nest)) {
    tterm = paste(
      tterm, "/",
      if (length(nest) > 1) paste0("(", paste(nest, collapse = " + "), ")") else nest
    )
  }
  rhs = paste0(tterm, rhs)

  ## Fixed effects ----
  if (fe != "none") {
    if (is.null(ivar)) {
      fes = reformulate(paste0(c(gvar, tvar), vs))
    } else {
      # unit FEs absorb the cohort FEs, but not cohort-specific control slopes
      # (unit-specific slopes would over-control with time-varying controls)
      fes = reformulate(c(
        ivar,
        paste0(tvar, vs),
        # fixest's double-bracket syntax: slopes only, without the cohort FEs
        if (!is.null(vs)) paste0(gvar, "[", vs, "]")
      ))
    }
    fes = paste(fes)[2]
  } else {
    fes = 0
    rhs = paste0(
      rhs,
      "+ i(",
      gvar,
      ", ref = ",
      gref,
      ") + i(",
      tvar,
      ", ref = ",
      tref,
      ")"
    )
  }

  ## Cohort-specific linear trends (as regular coefs, so they can be tested)
  if (isTRUE(trend)) {
    rhs = paste0(rhs, " + i(", gvar, ", ", tvar, ", ref = ", gref, ")")
  }

  ## Estimation ----

  ## Formula
  if (!is.null(xvar)) {
    # Formula with interaction
    # one could add gvar:xvar, but the result is equivalent
    Fml = as.Formula(paste(
      lhs,
      " ~ ",
      rhs,
      "|",
      fes
    ))
  } else {
    # formula without interaction
    Fml = as.Formula(paste(lhs, " ~ ", rhs, "|", fes))
  }

  ## Estimate
  if (is.null(family)) {
    est = feols(Fml, data = data, notes = FALSE, ...)
  } else if (negbin) {
    est = fenegbin(Fml, data = data, notes = FALSE, ...)
  } else {
    est = feglm(Fml, data = data, notes = FALSE, family = family, ...)
  }

  # catch for offset if/when passing to emfx later
  # hacky but works (i.e., overcomes the xpd / envir mismatch)
  if (!is.null(est$call$offset) && !is.null(est$model_info$offset)) {
    est$call$offset = reformulate(est$model_info$offset)
  }

  ## Overload class and new attributes (for post-estimation) ----
  class(est) = c("etwfe", class(est))
  attr(est, "etwfe") = list(
    yvar = lhs,
    ctrls = ctrls,
    gvar = gvar,
    tvar = tvar,
    xvar = xvar,
    ivar = ivar,
    gref = gref,
    tref = tref,
    cgroup = cgroup,
    fe = fe,
    wvar = wvar,
    trend = trend
  )

  ## Return ----
  return(est)
}
