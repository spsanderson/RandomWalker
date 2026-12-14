#' Simulate Coupled State-Dependent Diffusion Walks
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate paired coarse and fine paths with state-dependent drift and
#' diffusion using the Euler-Maruyama method. Each pair is driven by the
#' same Brownian motion.
#'
#' @details
#' Each update from the current position `x` adds `drift_fn(x) * dt` and
#' `diff_fn(x) * dW`, where `dW` is a mean-zero normal increment with
#' variance `dt`. Each axis follows the same scalar model with its own
#' Brownian increments. The initial position is included as the first row.
#'
#' The fine time step is half `.delta_time`. A coarse
#' increment sums the two corresponding fine increments. Each path
#' evaluates the coefficients at its own current position. The result
#' displays both paths on the coarse grid, which allows the fine-minus-coarse
#' difference to be used in discretization studies and multilevel estimators.
#' The time of each returned row is `(step_number - 1) * .delta_time`.
#'
#' @param .num_walks Positive integer number of independent walks or pairs.
#'   Default is 10.
#' @param .n_coarse Positive integer number of coarse updates per pair.
#'   The fine path takes twice as many updates. Default is 100.
#' @param .delta_time Finite positive time between returned rows. Default is 0.01.
#' @param .initial_value Finite starting position for each path and axis.
#'   Default is 1.
#' @param .drift_fn Function taking one current position and returning one
#'   finite number. Default is `function(x) -0.5 * (x - 1)`.
#' @param .diff_fn Function taking one current position and returning one
#'   finite number. Default is `function(x) 0.2 * sqrt(pmax(x, 1e-6))`.
#' @param .dimensions Number of independent axes (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with a factor `walk_number`, an integer
#'   `step_number` and `.n_coarse + 1` rows for each pair. The aligned fine
#'   positions are in `y` (1D), `x` and `y` (2D), or `x`, `y`, and `z` (3D)
#'   according to `.dimensions`.
#'
#'   Columns ending in `_coarse` give the coarse positions. In one dimension,
#'   `ml_diff` gives the fine-minus-coarse difference. In two or three
#'   dimensions, these columns are named `ml_diff_x`, `ml_diff_y`, and, when
#'   present, `ml_diff_z`.
#'
#'   Cumulative statistics are calculated per walk from the returned axis
#'   positions. On the y-axis, `cum_sum_y`, `cum_min_y`, `cum_max_y`, and
#'   `cum_mean_y` add `.initial_value` to the running sum, minimum, maximum,
#'   and mean of `y`, respectively. `cum_prod_y` is
#'   `.initial_value * cumprod(1 + y)` and is zero throughout when
#'   `.initial_value` is zero.
#'
#' @references
#' Saporiti, R., Nobile, F., & Jasra, A. (2026).
#' *Multilevel Markov Chain Monte Carlo for a Class of Partially Observed
#' Diffusions with Noiseless Observations*. arXiv:2612.00241.
#' \doi{10.48550/arXiv.2612.00241}
#'
#' @examples
#' set.seed(335)
#' coupled_sde_walk(.num_walks = 2, .n_coarse = 5)
#' coupled_sde_walk(.num_walks = 2, .n_coarse = 5, .drift_fn = function(x) -x,
#'                  .diff_fn = function(x) 0.2, .dimensions = 2)
#'
#' @name coupled_sde_walk
NULL

#' @rdname coupled_sde_walk
#' @export
coupled_sde_walk <- function(.num_walks = 10, .n_coarse = 100, .delta_time = 0.01,
                             .initial_value = 1,
                             .drift_fn = function(x) -0.5 * (x - 1),
                             .diff_fn = function(x) 0.2 * sqrt(pmax(x, 1e-6)),
                             .dimensions = 1) {
  # Checks
  counts <- list(.num_walks = .num_walks, .n_coarse = .n_coarse)
  limits <- c(.num_walks = .Machine$integer.max, .n_coarse = .Machine$integer.max %/% 2L)
  purrr::iwalk(counts, function(count, argument) {
    if (!is.numeric(count) || length(count) != 1L || !is.finite(count) ||
        count < 1 || count > limits[[argument]] || count != floor(count)) {
      limit <- format(limits[[argument]], scientific = FALSE)
      rlang::abort(paste0(argument, " must be a positive integer no larger than ", limit, "."))
    }
  })
  if (!is.numeric(.delta_time) || length(.delta_time) != 1L ||
      !is.finite(.delta_time) || .delta_time / 2 <= 0) {
    rlang::abort(".delta_time must be finite and positive at each simulated resolution.")
  }
  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L ||
      !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  if (!is.function(.drift_fn)) {
    rlang::abort(".drift_fn must be a function.")
  }
  if (!is.function(.diff_fn)) {
    rlang::abort(".diff_fn must be a function.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n_coarse)
  delta_time <- as.numeric(.delta_time)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  draw_count <- 2L * num_steps
  fine_time <- delta_time / 2
  noise_sd <- sqrt(fine_time)
  fine_indices <- 2L * seq_len(num_steps)
  aligned_indices <- c(1L, fine_indices + 1L)
  coarse_names <- paste0(dim_names, "_coarse")
  difference_names <- if (.dimensions == 1L) "ml_diff" else paste0("ml_diff_", dim_names)

  # Generate a single walk with independent increments for each axis.
  single_coupled_sde_walk <- function(walk_id, num_steps) {
    walks_per_dim <- purrr::map(dim_names, function(axis) {
      increments <- stats::rnorm(draw_count, sd = noise_sd)
      fine <- sde_euler_path(increments, fine_time, initial_value, .drift_fn, .diff_fn)

      # Each coarse step reuses the Brownian increments of its two fine steps.
      coarse_increments <- increments[fine_indices - 1L] + increments[fine_indices]
      coarse <- sde_euler_path(coarse_increments, delta_time, initial_value,
                                .drift_fn, .diff_fn)
      list(fine = fine[aligned_indices], coarse = coarse)
    })

    fine <- purrr::map(walks_per_dim, "fine")
    coarse <- purrr::map(walks_per_dim, "coarse")
    differences <- purrr::map2(fine, coarse, `-`)
    rand_walk_column_names(fine, dim_names, walk_id, num_steps + 1L) |>
      dplyr::bind_cols(stats::setNames(coarse, coarse_names),
                        stats::setNames(differences, difference_names))
  }

  # Compute all cumulative statistics in a single grouped operation.
  cum_exprs <- list()
  for (col in dim_names) {
    axis <- rlang::sym(col)
    cum_exprs[[paste0("cum_sum_", col)]] <- rlang::expr(!!initial_value + cumsum(!!axis))
    cum_exprs[[paste0("cum_prod_", col)]] <- if (initial_value == 0) 0 else {
      rlang::expr(!!initial_value * cumprod(1 + !!axis))
    }
    cum_exprs[[paste0("cum_min_", col)]] <- rlang::expr(!!initial_value + cummin(!!axis))
    cum_exprs[[paste0("cum_max_", col)]] <- rlang::expr(!!initial_value + cummax(!!axis))
    cum_exprs[[paste0("cum_mean_", col)]] <- rlang::expr(!!initial_value + cmean(!!axis))
  }

  res <- purrr::map(seq_len(num_walks), ~ single_coupled_sde_walk(.x, num_steps)) |>
    dplyr::bind_rows() |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  # Add attributes
  attr(res, "n") <- num_steps
  attr(res, "num_walks") <- num_walks
  attr(res, "periods") <- num_steps + 1L
  attr(res, "dimensions") <- as.integer(.dimensions)
  attr(res, "delta_time") <- delta_time
  attr(res, "initial_value") <- initial_value
  attr(res, "fns") <- "coupled_sde_walk"
  res
}

sde_euler_path <- function(increments, delta_time, initial_value, drift_fn, diff_fn) {
  positions <- numeric(length(increments) + 1L)
  positions[1L] <- initial_value
  for (step in seq_along(increments)) {
    current <- positions[step]
    drift <- drift_fn(current)
    if (!is.numeric(drift) || length(drift) != 1L || !is.finite(drift)) {
      rlang::abort(".drift_fn must return one finite number at each position.")
    }
    diffusion <- diff_fn(current)
    if (!is.numeric(diffusion) || length(diffusion) != 1L || !is.finite(diffusion)) {
      rlang::abort(".diff_fn must return one finite number at each position.")
    }
    positions[step + 1L] <- current + drift * delta_time + diffusion * increments[step]
  }
  positions
}
