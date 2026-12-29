#' Simulate Volterra Square-Root Variance Paths
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate a Volterra variance process on a uniform grid using a weighted
#' sum of exponential kernels. Each axis has its own Brownian path.
#'
#' @details
#' The grid includes time zero and `.t_max`, with spacing
#' `dt = .t_max / (.n - 1)`. The kernel at time `t` is
#' `sum(.weights * exp(-.rates * t))`. Weights are used as supplied, so
#' their sum sets the kernel value at zero.
#'
#' Factors start at zero. At each step let `v` be the previous variance
#' floored at zero. All factors on the same axis receive the same increment
#' `.kappa * (.theta - v) * dt + .xi * sqrt(v) * dW`, where `dW` is a
#' normal draw with mean zero and variance `dt`. Each factor is multiplied
#' by its decay coefficient before adding the increment. The new variance
#' is `.v0` plus the weighted sum of the updated factors.
#'
#' The default `"cir_trunc"` uses exponential decay and floors the reported
#' variance at zero, leaving the factors unchanged by the floor. This is
#' a discrete approximation. The `"euler"` scheme uses `1 - .rates * dt`
#' for decay and can return negative values. Large time steps relative to
#' the fastest decay rate can make Euler unstable.
#'
#' @param .num_walks Positive integer number of walks. Default is 10.
#' @param .n Number of observations per walk, including the initial variance.
#'   Must be an integer of at least 2. Default is 200.
#' @param .t_max Positive terminal time. Default is 1.
#' @param .v0 Nonnegative initial variance on each axis. Default is 0.04.
#' @param .theta Nonnegative mean-reversion level. Default is 0.04.
#' @param .kappa Nonnegative mean-reversion rate. Default is 2.
#' @param .xi Nonnegative volatility of variance. Default is 0.3.
#' @param .weights Positive kernel weights, one per factor. Default is
#'   `c(0.5, 0.5)`.
#' @param .rates Positive decay rates, one per weight. Default is `c(2, 20)`.
#' @param .scheme Update rule, either `"cir_trunc"` (default) or `"euler"`.
#' @param .initial_value Finite starting value for the cumulative features.
#'   It does not affect the variance path or its integral. Default is 0.
#' @param .dimensions Number of independent axes (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and simulated variances in `y` (1D), `x` and `y` (2D), or `x`, `y`, and
#'   `z` (3D). Attributes record the parameters and grid spacing `delta_time`.
#'
#'   The running integrated variance is `integrated_var` in 1D and has an
#'   axis suffix in higher dimensions, such as `integrated_var_x`. Following
#'   the prototype in issue #347, it sums `pmax(variance, 0) * dt` over
#'   all observations through the current row, starting at `.v0 * dt`.
#'
#'   Each axis also has five cumulative features per walk. For example,
#'   `cum_sum_y`, `cum_min_y`, `cum_max_y`, and `cum_mean_y` add
#'   `.initial_value` to the running sum, minimum, maximum, and mean of `y`.
#'   `cum_prod_y` starts at `.initial_value` and multiplies by `1 + y` at
#'   each observation.
#'
#' @references
#' Tanaka, A. (2026). *Brownian Information and Numerical Complexity of
#' Markovian Approximations of the Volterra Square-Root Process*.
#' arXiv:2612.37253. \doi{10.48550/arXiv.2612.37253}
#'
#' @examples
#' set.seed(347)
#' volterra_cir_walk(.num_walks = 2, .n = 6, .dimensions = 2)
#'
#' # Compare both updates using the same Brownian increments.
#' set.seed(347)
#' truncated <- volterra_cir_walk(1, 101)
#' set.seed(347)
#' euler <- volterra_cir_walk(1, 101, .scheme = "euler")
#' head(cbind(truncated$y, euler$y))
#'
#' @name volterra_cir_walk
NULL

#' @rdname volterra_cir_walk
#' @export
volterra_cir_walk <- function(.num_walks = 10, .n = 200, .t_max = 1,
                              .v0 = 0.04, .theta = 0.04, .kappa = 2, .xi = 0.3,
                              .weights = c(0.5, 0.5), .rates = c(2, 20),
                              .scheme = c("cir_trunc", "euler"),
                              .initial_value = 0, .dimensions = 1) {
  # Checks
  finite_scalar <- function(x) {
    is.numeric(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
  }
  if (!finite_scalar(.num_walks) || .num_walks < 1 ||
      .num_walks > .Machine$integer.max || .num_walks != floor(.num_walks)) {
    rlang::abort(".num_walks must be a positive integer.")
  }
  if (!finite_scalar(.n) || .n < 2 || .n > .Machine$integer.max || .n != floor(.n)) {
    rlang::abort(".n must be an integer of at least 2.")
  }
  if (!finite_scalar(.t_max) || .t_max / (.n - 1) <= 0) {
    rlang::abort(".t_max must give a finite positive time step.")
  }
  parameters <- list(.v0 = .v0, .theta = .theta, .kappa = .kappa, .xi = .xi)
  for (argument in names(parameters)) {
    value <- parameters[[argument]]
    if (!finite_scalar(value) || value < 0) {
      rlang::abort(paste(argument, "must be a finite nonnegative number."))
    }
  }
  kernel <- list(.weights = .weights, .rates = .rates)
  for (argument in names(kernel)) {
    value <- kernel[[argument]]
    if (!is.numeric(value) || !is.null(dim(value)) || !length(value) ||
        any(!is.finite(value)) || any(value <= 0)) {
      rlang::abort(paste(argument, "must be a nonempty vector of finite positive numbers."))
    }
  }
  if (length(.weights) != length(.rates)) {
    rlang::abort(".weights and .rates must have the same length.")
  }
  if (!finite_scalar(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!finite_scalar(.dimensions) || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  scheme <- rlang::arg_match(.scheme)

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  t_max <- as.numeric(.t_max)
  v0 <- as.numeric(.v0)
  theta <- as.numeric(.theta)
  kappa <- as.numeric(.kappa)
  xi <- as.numeric(.xi)
  weights <- as.numeric(.weights)
  rates <- as.numeric(.rates)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  dt <- t_max / (num_steps - 1L)
  truncate <- scheme == "cir_trunc"
  decay <- if (truncate) exp(-rates * dt) else 1 - rates * dt

  # All factors on one axis share the same Brownian increment.
  simulate_axis <- function(axis) {
    factors <- numeric(length(weights))
    variance <- numeric(num_steps)
    variance[1L] <- v0
    dw <- stats::rnorm(num_steps - 1L, sd = sqrt(dt))
    for (i in 2:num_steps) {
      previous <- max(variance[i - 1L], 0)
      step <- kappa * (theta - previous) * dt + xi * sqrt(previous) * dw[i - 1L]
      factors <- decay * factors + step
      variance[i] <- v0 + sum(weights * factors)
      if (truncate) variance[i] <- max(variance[i], 0)
    }
    variance
  }

  # Generate a single walk with independent axes
  single_volterra_cir_walk <- function(walk_id) {
    walks_per_dim <- purrr::map(dim_names, simulate_axis)
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }
  walks <- purrr::map(seq_len(num_walks), single_volterra_cir_walk)

  # Compute all cumulative statistics in a single grouped operation
  cum_exprs <- list()
  for (col in dim_names) {
    axis <- rlang::sym(col)
    key <- if (.dimensions == 1) "integrated_var" else paste0("integrated_var_", col)
    cum_exprs[[key]] <- rlang::expr(cumsum(pmax(!!axis, 0) * !!dt))
    cum_exprs[[paste0("cum_sum_", col)]] <- rlang::expr(cumsum(c(!!initial_value, !!axis))[-1L])
    cum_exprs[[paste0("cum_prod_", col)]] <- if (initial_value == 0) 0 else {
      rlang::expr(cumprod(c(!!initial_value, 1 + !!axis))[-1L])
    }
    cum_exprs[[paste0("cum_min_", col)]] <- rlang::expr(!!initial_value + cummin(!!axis))
    cum_exprs[[paste0("cum_max_", col)]] <- rlang::expr(!!initial_value + cummax(!!axis))
    cum_exprs[[paste0("cum_mean_", col)]] <- rlang::expr(!!initial_value + cmean(!!axis))
  }

  result <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  # Add attributes
  metadata <- list(n = num_steps, num_walks = num_walks, periods = num_steps,
                   fns = "volterra_cir_walk", dimensions = as.integer(.dimensions),
                   t_max = t_max, delta_time = dt, v0 = v0, theta = theta,
                   kappa = kappa, xi = xi, weights = weights, rates = rates,
                   scheme = scheme, initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
