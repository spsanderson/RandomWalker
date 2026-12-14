#' Generate Lévy Flights with Two Step-Length Regimes
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate Lévy flights that can switch between two Pareto step-length
#' distributions at each step. Optionally record the first exit from a finite
#' domain for each walk.
#'
#' @details
#' Each axis draws its own regime at each step. The heavy regime is selected
#' with probability `.p_heavy`, and the baseline regime is selected otherwise.
#' Within the selected regime, a uniform draw `u` gives a step length of
#' `.scale * (1 - u)^(-1 / alpha)`. An independent random sign gives the signed
#' displacement. Equal exponents give a single Pareto step-length distribution
#' for comparison. This two-Pareto model approximates the two step-length
#' regimes studied by Nunes, López, and Passerat de Silans (2026).
#'
#' The domain, when supplied, uses the same closed interval on each axis.
#' `.initial_value` must lie within that interval, including its endpoints.
#' An exit occurs at the first simulated step whose cumulative position is
#' below the lower bound or above the upper bound on any axis. All simulated
#' steps are returned, including those after the first exit.
#'
#' @param .num_walks Number of walks to generate. Default is 25.
#' @param .n Number of steps per walk. Default is 100.
#' @param .alpha_base Finite positive Pareto exponent for the baseline regime.
#'   Default is 1.8.
#' @param .alpha_heavy Finite positive Pareto exponent for the heavy regime.
#'   Must be at most `.alpha_base`. Default is 1.1.
#' @param .p_heavy Probability of choosing the heavy regime on each step and
#'   axis, between 0 and 1 inclusive. Default is 0.05.
#' @param .scale Finite positive minimum step length in either regime.
#'   Default is 1.
#' @param .initial_value Finite starting position used for the cumulative
#'   statistics on each axis. Default is 0.
#' @param .dimensions Number of dimensions (1, 2, or 3). Default is 1.
#' @param .domain_bounds Optional numeric vector `c(lower, upper)` with two
#'   finite bounds in increasing order. Default is `NULL`.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and the signed displacements in `y` (1D), `x` and `y` (2D), or `x`, `y`,
#'   and `z` (3D) according to `.dimensions`.
#'
#'   Each axis has cumulative statistics by walk. For example, `cum_sum_y`
#'   starts at `.initial_value` and adds each displacement in `y`. The columns
#'   `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value` to the
#'   running minimum, maximum, and mean of `y`. The product `cum_prod_y` starts
#'   at `.initial_value` and multiplies by `1 + y` at each step. It stays zero
#'   when `.initial_value` is zero. With `.domain_bounds`, `first_exit_step`
#'   repeats the first exit index on each row of the walk, or `NA_integer_`
#'   when the walk stays inside.
#'
#' @references
#' Nunes, I. C., López, J. P., & Passerat de Silans, T. (2026).
#' *Experimental investigation of Lévy flights for step-length distributions
#' with a length-dependent local power exponent*. Physical Review E, 114,
#' 044137. \doi{10.1103/rj1x-cwgn}. \url{https://arxiv.org/abs/2603.08666v2}
#'
#' @seealso \code{\link{custom_walk}} for user-supplied single-step generators.
#'
#' @examples
#' set.seed(336)
#' alternating_levy_walk(.num_walks = 2, .n = 8, .dimensions = 2,
#'                       .domain_bounds = c(-10, 10))
#'
#' # Use the same step-length recipe with custom_walk().
#' levy_step <- function() {
#'   alpha <- if (stats::runif(1) < 0.05) 1.1 else 1.8
#'   step_length <- (1 - stats::runif(1))^(-1 / alpha)
#'   sample(c(-1, 1), 1) * step_length
#' }
#' custom_walk(.num_walks = 2, .n = 8, .custom_fns = levy_step)
#'
#' @name alternating_levy_walk
NULL

#' @rdname alternating_levy_walk
#' @export
alternating_levy_walk <- function(.num_walks = 25, .n = 100, .alpha_base = 1.8,
                                  .alpha_heavy = 1.1, .p_heavy = 0.05, .scale = 1,
                                  .initial_value = 0, .dimensions = 1,
                                  .domain_bounds = NULL) {

  # Checks
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value > .Machine$integer.max || value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  positive <- list(.alpha_base = .alpha_base, .alpha_heavy = .alpha_heavy,
                   .scale = .scale)
  for (argument in names(positive)) {
    value <- positive[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) || value <= 0) {
      rlang::abort(paste(argument, "must be a finite positive number."))
    }
  }
  if (.alpha_heavy > .alpha_base) {
    rlang::abort(".alpha_heavy must be less than or equal to .alpha_base.")
  }
  if (!is.numeric(.p_heavy) || length(.p_heavy) != 1L || !is.finite(.p_heavy) ||
      .p_heavy < 0 || .p_heavy > 1) {
    rlang::abort(".p_heavy must be a finite probability between 0 and 1.")
  }
  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  if (!is.null(.domain_bounds)) {
    if (!is.numeric(.domain_bounds) || !is.null(dim(.domain_bounds)) ||
        length(.domain_bounds) != 2L || any(!is.finite(.domain_bounds)) ||
        .domain_bounds[1L] >= .domain_bounds[2L]) {
      rlang::abort(".domain_bounds must be NULL or two finite bounds in increasing order.")
    }
    if (.initial_value < .domain_bounds[1L] || .initial_value > .domain_bounds[2L]) {
      rlang::abort(".initial_value must lie within .domain_bounds.")
    }
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  alpha_base <- as.numeric(.alpha_base)
  alpha_heavy <- as.numeric(.alpha_heavy)
  p_heavy <- as.numeric(.p_heavy)
  scale <- as.numeric(.scale)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  # Generate a single walk with independent steps on each axis
  single_alternating_levy_walk <- function(walk_id, num_steps) {
    walks_per_dim <- purrr::map(dim_names, function(axis) {
      is_heavy <- stats::runif(num_steps) < p_heavy
      alpha <- dplyr::if_else(is_heavy, alpha_heavy, alpha_base)
      u <- stats::runif(num_steps)
      step_length <- scale * (1 - u)^(-1 / alpha)
      if (scale < 1) {
        # Apply the scale before exponentiating if the unscaled length overflowed.
        overflow <- is.infinite(step_length)
        step_length[overflow] <- exp(log(scale) - log1p(-u[overflow]) / alpha[overflow])
      }
      signs <- sample(c(-1, 1), num_steps, replace = TRUE)
      signs * step_length
    })

    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  walks <- purrr::map(seq_len(num_walks), ~ single_alternating_levy_walk(.x, num_steps))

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

  if (!is.null(.domain_bounds)) {
    position_columns <- paste0("cum_sum_", dim_names)
    lower <- .domain_bounds[1L]
    upper <- .domain_bounds[2L]
    cum_exprs[["first_exit_step"]] <- rlang::expr(match(
      TRUE, dplyr::if_any(dplyr::all_of(!!position_columns), ~ .x < !!lower | .x > !!upper)
    ))
  }

  result <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  metadata <- list(n = num_steps, num_walks = num_walks, periods = num_steps,
                   fns = "alternating_levy_walk", dimensions = as.integer(.dimensions),
                   alpha_base = alpha_base, alpha_heavy = alpha_heavy, p_heavy = p_heavy,
                   scale = scale, initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  if (!is.null(.domain_bounds)) {
    attr(result, "domain_bounds") <- as.numeric(.domain_bounds)
  }
  result
}
