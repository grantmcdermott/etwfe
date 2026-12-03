# Changelog

## etwfe 0.6.2.99 (development version)

### New features

- Support for non-binary treatments (e.g., continuous doses or counts)
  via the new `etwfe(..., wvar = <wvar>)` argument, following
  [Wooldridge (2026)](https://doi.org/10.2139/ssrn.7530698). Each
  cohort-period cell gets its own slope on `wvar`, which
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) then
  aggregates as usual. Requires unit fixed effects (`ivar`) and a linear
  model. ([\#94](https://github.com/grantmcdermott/etwfe/issues/94))
  - By default,
    [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md)
    reports the slope (effect per unit of `wvar`). The new
    `emfx(..., wlevels = ...)` argument instead returns effects at each
    unit’s observed treatment level (`"observed"`), or at fixed
    treatment levels (a numeric vector, or a function such as `fivenum`,
    *a la*
    [`marginaleffects::datagrid()`](https://rdrr.io/pkg/marginaleffects/man/datagrid.html)),
    relative to no treatment. Fixed levels are plotted as separate
    (dodged) groups.
  - Event studies with the never-treated control group
    (`cgroup = "never"`) are also supported, with binary pre-treatment
    leads for testing pre-trends.
- New `walmart` dataset of Walmart store openings and county retail
  employment (1977-1999), as used in Wooldridge
  ([2026](https://doi.org/10.2139/ssrn.7530698)). This is a subset of
  the data originally constructed by Brown and Butts
  ([2025](https://doi.org/10.1016/j.jeconom.2025.106013)), and is
  included with their kind permission.
- New functionality for testing and accounting for pre-trends.
  ([\#94](https://github.com/grantmcdermott/etwfe/issues/94),
  [\#97](https://github.com/grantmcdermott/etwfe/issues/97))
  - The
    [`pretrends()`](https://grantmcdermott.com/etwfe/reference/pretrends.md)
    function jointly tests for pre-trends in `etwfe` model objects,
    following Wooldridge
    ([2025](https://doi.org/10.1007/s00181-025-02807-z), Sec. 7).
    Specifically, it tests either: 1) the cohort-specific trends for
    `etwfe` models estimated with `trend = TRUE` (see next bullet) and
    (the default) `cgroup = "notyet"`, or 2) the pre-treatment effects
    for `etwfe` models estimated with `cgroup = "never"`. This function
    is a thin wrapper around
    [`fixest::wald()`](https://lrberge.github.io/fixest/reference/wald.html)
    that saves users from having to write regular expressions for the
    relevant coefficient names.
  - `etwfe(..., trend = TRUE)` argument for including cohort-specific
    linear trends, for both binary and non-binary treatments. This
    relaxes the parallel trends assumption, which can matter when
    pre-trend tests suggest that it is violated. See the vignette for
    examples. Only available for `cgroup = "notyet"` and requires at
    least two pre-treatment periods for each treated cohort.

### Breaking changes

- [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) now
  reports “unconditional” standard errors by default, via
  [`marginaleffects::vcovUnconditional()`](https://rdrr.io/pkg/marginaleffects/man/vcovUnconditional.html).
  These account for sampling variation in the covariate distribution
  over which treatment effects are averaged, and automatically inherit
  any one-way clustering from the original
  [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md)
  model. Exceptions (compressed data, multiway clustering) fall back to
  the model’s conditional variance-covariance matrix. Use
  `emfx(..., vcov = TRUE)` to recover the previous default. Requires a
  recent version of **marginaleffects**. Thanks to
  [@pedrohcgs](https://github.com/pedrohcgs) for the upstream
  implementation and [@snhansen](https://github.com/snhansen) for
  theoretical guidance.
  ([\#48](https://github.com/grantmcdermott/etwfe/issues/48))
- [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) now
  aggregates using the regression weights of the original
  [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) model
  (e.g., `etwfe(..., weights = ~pop)`). Previously, these weights were
  used for estimation, but ignored when averaging the resulting
  treatment effects, so that
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md)
  reported unweighted ATTs. Results for unweighted models are
  unaffected.

### Performance

- Dramatic (10-40x) speed-ups for
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md), thanks
  to upstream **marginaleffects** support for analytic Jacobians
  (vincentarelbundock/marginaleffects#1769). Moreover, standard errors
  gain improved precision due to their exact analytic derivations.
  ([\#90](https://github.com/grantmcdermott/etwfe/issues/90))
  - As a side-effect of the fast + exact analytic path, the default
    `emfx(..., compress = "auto")` now falls back to `FALSE` (i.e., no
    data compression). Data compression was mainly aimed at reducing
    computation costs, which the analytic solution largely obviates.
    Furthermore, it cannot support the new default of unconditional
    standard errors.

### Documentation

- The examples now use the `base_stagg` dataset from **fixest**, and run
  as part of the package checks. The introductory vignette continues to
  use `mpdta` from **did**. The “Performance tips” sections have been
  replaced by a brief “Performance” note, since the old workarounds
  (turning off standard errors, compressing the data) are no longer
  needed.

### Bug fixes

- `etwfe(..., family = "negbin")` now works, as documented. Previously,
  it errored because
  [`fixest::feglm()`](https://lrberge.github.io/fixest/reference/feglm.html)
  has no `"negbin"` family. Negative binomial models are now estimated
  with
  [`fixest::fenegbin()`](https://lrberge.github.io/fixest/reference/femlm.html),
  which estimates the dispersion parameter (theta) jointly with the
  treatment effects. Since
  [`fenegbin()`](https://lrberge.github.io/fixest/reference/femlm.html)
  cannot drop collinear terms, the treatment cells are built from a
  helper cohort variable, so that their coefficients are labelled
  `.Dtreat:.<gvar>::<g>:<tvar>::<t>`. For these models,
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) falls
  back to the model’s (conditional) variance-covariance matrix with a
  warning, and `weights` are not supported.
  ([\#63](https://github.com/grantmcdermott/etwfe/issues/63),
  [\#93](https://github.com/grantmcdermott/etwfe/issues/93))

- [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) no
  longer errors when `family` is a family object (e.g.,
  [`poisson()`](https://rdrr.io/r/stats/family.html) or
  `MASS::negative.binomial(theta = 1)`) and `fe` is left at its default.
  ([\#93](https://github.com/grantmcdermott/etwfe/issues/93))

- [`plot.emfx()`](https://grantmcdermott.com/etwfe/reference/plot.emfx.md)
  no longer errors for objects without standard errors (e.g.,
  `emfx(..., vcov = FALSE)`), and plots point estimates only instead.

- With unit-level fixed effects (`ivar`) and `fe = "vs"`, the control
  variables now get cohort-specific (rather than unit-specific) slopes,
  matching the Wooldridge specification and the equivalent `fe = "feo"`
  model. The previous unit-specific slopes were redundant for
  time-constant controls, but over-controlled for time-varying controls
  and could change the treatment effect estimates.

- The default `fe` for linear models is now `"vs"` (varying slopes), as
  documented. Previously, an internal typo meant that the default
  silently resolved to `"feo"` instead. Treatment effect estimates are
  unaffected, but the returned model object contains fewer nuisance
  parameters.

- Improved automatic selection of the reference (never-treated) cohort.
  If several `gvar` values fall outside the range of `tvar` (e.g., `0`
  and `2009` for a 2003–2007 panel),
  [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) now
  picks the value farthest from the panel and warns about the ambiguity.
  Previously, it always preferred the value above the range, which could
  mistake late-treated units for the never-treated group. Thanks to
  [@umor](https://github.com/umor) for the report and fix.
  ([\#89](https://github.com/grantmcdermott/etwfe/issues/89))

- [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) now
  warns if any cohort has no pre-treatment observations. Their effects
  are not identified from within-cohort variation, but are still
  included in aggregated ATTs.
  ([\#89](https://github.com/grantmcdermott/etwfe/issues/89))

- Missing values (e.g., in the outcome) no longer contaminate results.
  [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) now
  drops incomplete cases (including missing formula `weights`) before
  demeaning any controls, and
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md)
  aggregates over the estimation sample only. Previously,
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md)
  averaged over all rows of the original data, which yielded incorrect
  ATTs and caused the default unconditional standard errors to error.
  ([\#91](https://github.com/grantmcdermott/etwfe/issues/91))

- [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) now
  throws an informative error for models estimated with `lean = TRUE`,
  which were never supported.
  ([\#92](https://github.com/grantmcdermott/etwfe/issues/92))

## etwfe 0.6.2

CRAN release: 2026-03-23

### Internals

- Minor test fixes to match upstream `fixest` updates. Thanks to
  [@lrberge](https://github.com/lrberge).
  ([\#84](https://github.com/grantmcdermott/etwfe/issues/84))

## etwfe 0.6.1

CRAN release: 2026-03-16

### Bug fixes

- Fix bug where changing the factor reference level of `xvar` would
  affect treatment effect estimates. Thanks to
  [@umor](https://github.com/umor) for the detailed report and PR.
  ([\#72](https://github.com/grantmcdermott/etwfe/issues/72),
  [\#73](https://github.com/grantmcdermott/etwfe/issues/73))
- Import
  [`fixest::i`](https://lrberge.github.io/fixest/reference/i.html) as
  part of the package namespace to avoid edge case where the estimation
  would fail with boolean covariates. Thanks to
  [@SMasa11](https://github.com/SMasa11) for the report in
  [\#70](https://github.com/grantmcdermott/etwfe/issues/70).
  ([\#78](https://github.com/grantmcdermott/etwfe/issues/78))
- Fix bug where `emfx` estimations fail due to a name collision between
  arguments and variables (e.g., if the input datasets has a column
  called `gvar`). Thanks to [@chase-eck](https://github.com/chase-eck)
  for the report in
  [\#79](https://github.com/grantmcdermott/etwfe/issues/79) and fix in
  [\#80](https://github.com/grantmcdermott/etwfe/issues/80).

### Documentation

- Fix a documentation bug in the vignette. Thanks to
  [@RichardPatterson](https://github.com/RichardPatterson) for flagging
  in [\#61](https://github.com/grantmcdermott/etwfe/issues/61).

### Internals

- Bump the dependency version for several upstream packages, which
  should result in better performance and faster install times. Note
  that **fixest** 0.13.2 introduced a breaking change to its default
  `vcov` (now always `"iid"`), which may affect `etwfe` results if the
  user did not explicitly provide a `vcov` argument.
- Update Wooldridge (2021) ref with the published version,
  i.e. Wooldridge (2025).
- Update maintainer email.

## etwfe 0.6.0

CRAN release: 2025-09-03

**etwfe** v0.6.0 returns to CRAN after addressing some failures due to
upstream dependency changes. Apologies for any inconvenience caused.

### Breaking changes

- The default behaviour of the `etwfe(..., fe = <string>)` argument now
  hinges on the type of model family. For Gaussian models, we use the
  same `"vs"` (varying slopes) option as before. But for non-linear
  families like Poission, we now default to `"none"`. This is to
  preserve the correct VCOV behaviour of these models once they are
  passed to
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md), thus
  matching the new upstream logic of **marginaleffects**. (Briefly: the
  standard errors of these non-linear families cannot be computed
  correctly with derivative methods on estimations where the
  fixed-effects have been abstracted away; see
  [marginaleffects#1487](https://github.com/vincentarelbundock/marginaleffects/issues/1487)
  for more details.) Technically this is a breaking change, but it
  requires no changes on the user side and the end result should be
  identical in most cases. The only change you might see is that the
  standard errors from estimations with non-linear families will be
  slightly different/corrected.
  ([\#67](https://github.com/grantmcdermott/etwfe/issues/67))

### New Features

- The new `emfx(..., window = <numeric>)` argument allows users to
  restrict the temporal window around the treatment event, thereby
  narrowing the consideration horizon. This may prove helpful for cases
  with a large number of pre- and/or post-treatment periods. Thanks to
  [@fhollenbach](https://github.com/fhollenbach) for the initial
  suggestion and implementation.
  ([\#46](https://github.com/grantmcdermott/etwfe/issues/46))

### Bug fixes

- Fix bug where a superfluous factor or character column could cause the
  compression step in `emfx(..., compress = TRUE)` to fail. Thanks to
  [@umor](https://github.com/umor) for reporting in
  [\#66](https://github.com/grantmcdermott/etwfe/issues/66).

### Internals

- Bump **marginaleffects** dependency to 0.29.0.
- Bump **tinyplot** depencency to v0.4.2.

## etwfe 0.5.0

CRAN release: 2024-12-16

### New features

- New `emfx` arguments:
  - `emfx(..., predict = c("response", "link"))`, where the latter
    allows for obtaining the linear prediction for non-linear models.
    Internally passed as `marginaleffects::slopes(..., type = predict)`,
    thus avoiding a clash with the topline
    `emfx(..., type = <aggregration_type>)` argument.
    ([\#49](https://github.com/grantmcdermott/etwfe/issues/49))
- `emfx(..., lean = <logical>)`. Default value is `FALSE`, but switching
  to `TRUE` will ensure a light return object that strips away
  data-heavy attributes (e.g., copies of the original model). These
  attributes are unlikely to be needed as part of the
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md)
  workflow, so we may change the default to `lean = TRUE` in a future
  version of **etwfe**.
  ([\#51](https://github.com/grantmcdermott/etwfe/issues/51),
  [\#58](https://github.com/grantmcdermott/etwfe/issues/58))
- Native
  [`plot.emfx()`](https://grantmcdermott.com/etwfe/reference/plot.emfx.md)
  method (via a **tinyplot** backend) for visualizing `emfx` objects.
  ([\#54](https://github.com/grantmcdermott/etwfe/issues/54))

### Superseded arguments

- The `collapse` argument in
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) is
  superseded by `compress`. The older argument is retained as an alias
  for backwards compatibility, but will now trigger a message, nudging
  users to switch to `compress` instead. The end result will be
  identical, though. This cosmetic change was motivated by a desire to
  be more consistent with the phrasing used in the literature (i.e., on
  performance-boosting within group compression and weighting). See Wong
  *et al.* ([2021](https://doi.org/10.48550/arXiv.2102.11297)), for
  example. ([\#57](https://github.com/grantmcdermott/etwfe/issues/57))

### Documentation

- Various documentation improvements, including the addition of a
  “never” treated control group example in the vignette and fixing some
  confusing typos (e.g., refering to wrong default arguments).

## etwfe 0.4.0

CRAN release: 2024-02-27

### Bug fixes

- Fix ATT calculation for the never-treated case (i..e,
  `cgroup = "never`) due to incorrect subsetting prior to recovering the
  marginal effects. Thanks to
  [@paulofelipe](https://github.com/paulofelipe) for reporting
  ([\#37](https://github.com/grantmcdermott/etwfe/issues/37)).
- Avoid (where possible) or error out if user supplies reserved “group”
  variable in formula
  ([\#41](https://github.com/grantmcdermott/etwfe/issues/41)).

### Documentation

- Fix missing autolinks in documentation due to markdown formatting
  ([\#44](https://github.com/grantmcdermott/etwfe/issues/44)
  [@etiennebacher](https://github.com/etiennebacher)).

## etwfe 0.3.5

CRAN release: 2023-12-01

### Internal

- Update tests to match upstream changes to **fixest**.
- Update maintainer email address.

## etwfe 0.3.4

CRAN release: 2023-06-19

### Internal

- Update tests to match upstream changes to **marginaleffects**
  ([\#36](https://github.com/grantmcdermott/etwfe/issues/36)
  [@vincentarelbundock](https://github.com/vincentarelbundock)).

## etwfe 0.3.3

CRAN release: 2023-05-27

### Internal

- Rejigged some internal tests following upstream changes to
  **marginaleffects**
  ([\#35](https://github.com/grantmcdermott/etwfe/issues/35)
  [@vincentarelbundock](https://github.com/vincentarelbundock)).

## etwfe 0.3.2

CRAN release: 2023-05-02

### Bug fixes

- Fixed internal centering procedure and handling of multiple covariate
  levels ([\#30](https://github.com/grantmcdermott/etwfe/issues/30),
  [\#31](https://github.com/grantmcdermott/etwfe/issues/31)). These
  fixes should have no impact on the main ATT estimates (i.e., typical
  use of the package). But it may lead to differences in the
  heterogeneous ATTs—i.e., via the `xvar` arg—which were incorrectly
  estimated in some cases. Thanks to
  [@PhilipCarthy](https://github.com/PhilipCarthy) for flagging and to
  [@frederickluser](https://github.com/frederickluser) for helpful
  discussions

- Fixed internal and upstream bug which was causing model offsets to
  error ([\#28](https://github.com/grantmcdermott/etwfe/issues/28),
  thanks [@mariofiorini](https://github.com/mariofiorini) for the
  initial report and several others for helpful discussion). Note that
  this fix requires **insight** \>= 0.19.1.8, which is the development
  version at the time of writing. More information available here:
  <https://github.com/easystats/insight/pull/759>

## etwfe 0.3.1

CRAN release: 2023-02-28

### Internal

- Minor updates to internal code and some unit tests to match
  forthcoming updates to **marginaleffects** 0.10.0. The latter update
  also brings some notable performance improvements to
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md).

### Other

- Some documentation improvements.
- The Examples have been wrapped in `\dontrun` to avoid triggering CRAN
  NOTEs on Windows for exceeding 5 seconds execution time. Note that the
  package homepage still runs these Examples if users want to inspect
  the output online.

## etwfe 0.3.0

CRAN release: 2023-02-08

### New features and enhancements

- Support for estimating heterogeneous treatment effects via the new
  `etwfe(..., xvar = <xvar>` argument
  ([\#16](https://github.com/grantmcdermott/etwfe/issues/16), thanks to
  [@frederickluser](https://github.com/frederickluser)). Automatically
  extends to
  [`emfx()`](https://grantmcdermott.com/etwfe/reference/emfx.md) via the
  latter’s `by_xvar` argument
  ([\#21](https://github.com/grantmcdermott/etwfe/issues/21)). More
  details are provided in the dedicated “Heterogeneous treatment
  effects” section of the vignette and help documentation

- The new `emfx(..., collapse = TRUE)` argument can substantially reduce
  estimation times for large datasets
  ([\#19](https://github.com/grantmcdermott/etwfe/issues/19), thanks
  [@frederickluser](https://github.com/frederickluser)). This
  performance boost does trade off against a loss in estimate accuracy.
  But testing suggests that the difference is relatively minor for
  typical use cases (i.e., results are equivalent up to the 1st or 2nd
  significant decimal place, and sometimes even better). Please let us
  know if you find edge cases where this is not true. More details are
  available in the dedicated “Performance tips” section of the vignette
  and help documentation, including advice for combining collapsing with
  `emfx(..., vcov = FALSE)` (which yields an even more dramatic speed
  boost but at a cost of not reporting any standard errors).

- Users can now use a 1 on the fml RHS to indicate that there are no
  control variables as part of the `etwfe` call,
  e.g. `etwfe(y ~ 1, ...)`. This provides a second way of indicating no
  controls, alongside the existing 0 option, e.g. `etwfe(y ~ 0, ...)`

### Bug fixes

- Internal code and tests have been updated to account for some upstream
  breaking changes in **marginaleffects** 0.9.0
  ([\#20](https://github.com/grantmcdermott/etwfe/issues/20), thanks
  [@vincentarelbundock](https://github.com/vincentarelbundock)). From
  the user side, the most notable changes are that we no longer have to
  call [`summary()`](https://rdrr.io/r/base/summary.html) on `emfx`
  objects for pretty printing, and that the (former) “dydx” column of
  the resulting object is now named “estimate”. These changes are
  reflected in the updated documentation.

### Other

- Various documentation improvements. For example, the aforementioned
  sections on Heterogeneous TEs and Performance tips. I have also
  removed some warnings about the use of time-varying controls
  ([\#17](https://github.com/grantmcdermott/etwfe/issues/17)). In truth,
  I can’t quite recall why I included these warnings in the first place
  and testing confirms that it does not appear to pose a problem for the
  ETWFE framework. Thanks to Felix Pretis for prompting me to revisit
  this implicit restriction, including forwarding some relevant
  correspondence with Prof. Wooldridge.

- **data.table** is added to Imports and thus becomes a direct
  dependency. It was already an indirect dependency through
  **marginaleffects**.

- It’s now possible to install the development version of the package
  from R-universe. Details are provided in the README.

## etwfe 0.2.0

CRAN release: 2023-01-11

### Bug fixes and breaking changes

- The `.Dtreat` indicator variable created during the `etwfe` call is
  now logical instead of integer
  ([\#14](https://github.com/grantmcdermott/etwfe/issues/14)). This fix
  yields slightly different effect sizes for `emfx` output when applied
  to non-linear model families (e.g., `etwfe(..., family = "poisson")`.
  The reason is that we are now implicitly calling
  [`marginaleffects::comparisons`](https://rdrr.io/pkg/marginaleffects/man/comparisons.html)
  under the hood rather than `marginaleffects::marginaleffects`. Note
  that the main `etwfe` coefficients (for any family) are unaffected,
  and the same is also true for `emfx` when applied to a linear model
  (i.e., the default).

- The (optional) `ivar` argument of
  [`etwfe()`](https://grantmcdermott.com/etwfe/reference/etwfe.md) has
  been moved down the argument order list from second position to fifth
  (i.e., after the `data` argument). This means that the four required
  arguments of function now occupy the top positions, which could enable
  shorter, unnamed notation like `etwfe(y ~ x, year, cohort, dat)`.

### New features and enhancements

- `emfx` now allows (time-invariant) interacted control variables on the
  fml RHS.

- `emfx` now has a `post_only` logical argument, which may be useful for
  plotting aesthetics (but not inference). See the example in the
  introductory vignette.

- Various improvements to the documentation (restructuring, fixed typos,
  etc.)

## etwfe 0.1.0

CRAN release: 2022-12-14

- Initial release.
