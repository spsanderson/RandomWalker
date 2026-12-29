#' Generate Damped Random Walks
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate a zero-mean Ornstein-Uhlenbeck process at equally spaced times
#' on one, two, or three independent axes.
#'
#' @details
#' The first observation on each axis is `.initial_value`. Every subsequent
#' state is `phi` times the previous state plus an independent normal draw
#' with mean zero and standard deviation `.sigma * sqrt(1 - phi^2)`, where
#' `phi = exp(-.delta_time / .tau)`. Setting `.sigma = 0` gives deterministic
#' exponential decay. After one damping time the expected state is the
#' starting value divided by `exp(1)`.
#'
#' @param .num_walks Positive integer number of walks. Default is 10.
#' @param .n Positive integer number of observations per walk, including the
#'   initial state. Default is 200.
#' @param .tau Positive damping time in the same units as `.delta_time`.
#'   Default is 20.
#' @param .sigma Nonnegative stationary standard deviation. Default is 1.
#' @param .delta_time Positive interval between observations. Default is 1.
#' @param .initial_value Finite starting state on each axis. Default is 0.
#' @param .dimensions Number of dimensions (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and the simulated states in `y` (1D), `x` and `y` (2D), or `x`, `y`, and
#'   `z` (3D) according to `.dimensions`. Attributes record the parameters.
#'
#'   Each walk has five cumulative columns per axis. For example, `cum_sum_y`,
#'   `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value` to the
#'   running sum, minimum, maximum, and mean of the states, including the first
#'   observation. The running product `cum_prod_y` starts at `.initial_value`
#'   and multiplies by `1 + y` at each step.
#'
#' @references
#' Diaz Hernandez, A., Hazboun, J. S., Wright, D., & Varga, G. V. (2026).
#' *Significance of periodicity in AGN light curves with the Karhunen-Loeve
#' Expansion*. arXiv:2612.25642. \doi{10.48550/arXiv.2612.25642}
#'
#' @seealso [drw_spectral_summary()] for frequency-domain comparisons.
#'
#' @examples
#' set.seed(344)
#' damped_random_walk(.num_walks = 2, .n = 5, .dimensions = 2)
#'
#' # Halve the initial state at each observation.
#' damped_random_walk(1, 4, .tau = 1, .sigma = 0, .delta_time = log(2),
#'                    .initial_value = 8)$y
#'
#' @name damped_random_walk
NULL

#' @rdname damped_random_walk
#' @export
damped_random_walk <- function(.num_walks = 10, .n = 200, .tau = 20, .sigma = 1,
                               .delta_time = 1, .initial_value = 0, .dimensions = 1) {
  # Checks
  finite_scalar <- function(x) {
    is.numeric(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
  }
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!finite_scalar(value) || value < 1 || value > .Machine$integer.max ||
        value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  if (!finite_scalar(.tau) || .tau <= 0) {
    rlang::abort(".tau must be a finite positive number.")
  }
  if (!finite_scalar(.sigma) || .sigma < 0) {
    rlang::abort(".sigma must be a finite nonnegative number.")
  }
  if (!finite_scalar(.delta_time) || .delta_time <= 0) {
    rlang::abort(".delta_time must be a finite positive number.")
  }
  if (!finite_scalar(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!finite_scalar(.dimensions) || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  tau <- as.numeric(.tau)
  sigma <- as.numeric(.sigma)
  delta_time <- as.numeric(.delta_time)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  rate <- delta_time / tau
  phi <- exp(-rate)
  # Evaluate 1 - phi^2 accurately even when phi rounds to one.
  innov_sd <- if (rate < .Machine$double.xmin) {
    # For subnormal ratios, take square roots before dividing.
    sigma * (sqrt(2 * delta_time) / sqrt(tau))
  } else {
    sigma * sqrt(-expm1(-2 * rate))
  }

  # Generate a single walk with independent innovations on each axis
  single_damped_random_walk <- function(walk_id) {
    walks_per_dim <- purrr::map(dim_names, function(axis) {
      if (num_steps == 1L) return(initial_value)
      eps <- stats::rnorm(num_steps - 1L, sd = innov_sd)
      path <- stats::filter(eps, phi, method = "recursive", init = initial_value)
      c(initial_value, as.numeric(path))
    })
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  walks <- purrr::map(seq_len(num_walks), single_damped_random_walk)

  # Compute all cumulative statistics in a single grouped operation
  cum_exprs <- list()
  for (col in dim_names) {
    axis <- rlang::sym(col)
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

  metadata <- list(n = num_steps, num_walks = num_walks, periods = num_steps,
                   fns = "damped_random_walk", dimensions = as.integer(.dimensions),
                   tau = tau, sigma = sigma, delta_time = delta_time,
                   initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
