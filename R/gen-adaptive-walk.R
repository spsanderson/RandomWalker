#' Choose the Number of Random Walks from a Pilot Sample
#'
#' @family Generator Functions
#' @family Custom Distributions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Estimate how many independent walks are needed for a target standard
#' error of the mean terminal `y` value. Keep the pilot walks and generate
#' only the additional walks needed, up to the specified limit.
#'
#' @details
#' The terminal value is the last returned `y` in step order, even when
#' sampling returns fewer than `.n` steps. It is the generated value,
#' not the cumulative sum. With pilot sample variance `v`, the budget is
#' `ceiling(.gamma * v / .se_target^2)`, bounded by `.pilot_walks` and
#' `.max_walks`. The estimated standard error is `sqrt(v / budget)`.
#' Sampling variability and the cap can prevent meeting the target.
#'
#' A prior is subtracted from each axis at matching steps within each walk.
#' Use [summarize_walks()] on `residual_y` to summarize deviations from the
#' baseline. A fixed baseline shifts the mean without changing the variance
#' across walks at a given step.
#'
#' @param .walk_fn Generator accepting `.num_walks` and `.n` and returning a
#'   data frame with `walk_number`, `step_number` (starting at one), and
#'   finite numeric axes. All walks must have the same number of steps.
#' @param .n Positive integer number of steps requested from the generator.
#' @param .se_target Positive target standard error of the terminal mean.
#' @param .gamma Safety factor greater than one for the variance estimate.
#' @param .pilot_walks Number of pilot walks, at least two.
#' @param .max_walks Maximum total count, including the pilot walks.
#' @param ... Named generator arguments, such as `.mu`, `.sd`, `.samp`,
#'   `.dimensions` (1, 2, or 3), or `.initial_value`. The wrapper supplies
#'   `.num_walks` automatically. A supplied `.seed` initializes the pilot.
#'   The generator receives `.seed = NULL` for additional walks to continue
#'   the same random-number stream.
#' @param .prior Optional finite numeric baseline shared across axes. Supply
#'   one value or a vector with one value per returned step.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and generated axes `y` (1D), `x` and `y` (2D), or `x`, `y`, and `z` (3D)
#'   according to `.dimensions`. Each axis has running sum, product, minimum,
#'   maximum and mean columns. The initial
#'   value offsets the sum, minimum, maximum and mean and multiplies the
#'   running product of one plus the axis value. With a prior, each axis
#'   also has a residual column such as `residual_y`. Attributes
#'   When available, `source_fns` identifies the underlying generator.
#'   `adaptive_n_walks` and `estimated_se` report the budget and pilot-based
#'   standard error.
#'
#' @examples
#' set.seed(325)
#' walks <- adaptive_walk(.n = 10, .se_target = 0.02, .samp = FALSE,
#'                        .prior = seq(0, 0.1, length.out = 10))
#' head(walks)
#'
#' @name adaptive_walk
NULL

#' @rdname adaptive_walk
#' @importFrom rlang %||%
#' @export
adaptive_walk <- function(.walk_fn = random_normal_walk, .n = 100,
                          .se_target = 0.5, .gamma = 1.2,
                          .pilot_walks = 30, .max_walks = 2000,
                          ..., .prior = NULL) {
  # Checks
  finite_scalar <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x)
  if (!is.function(.walk_fn)) {
    rlang::abort(".walk_fn must be a function.")
  }
  counts <- list(.n = .n, .pilot_walks = .pilot_walks, .max_walks = .max_walks)
  purrr::iwalk(counts, function(value, argument) {
    if (!finite_scalar(value) || value < 1 || value > .Machine$integer.max ||
        value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  })
  if (.pilot_walks < 2 || .max_walks < .pilot_walks) {
    rlang::abort("Require 2 <= .pilot_walks <= .max_walks.")
  }
  if (!finite_scalar(.se_target) || .se_target <= 0) {
    rlang::abort(".se_target must be a positive finite number.")
  }
  if (!finite_scalar(.gamma) || .gamma <= 1) {
    rlang::abort(".gamma must be a finite number greater than one.")
  }
  if (!is.null(.prior) && (!is.numeric(.prior) || !is.null(dim(.prior)) ||
                          !length(.prior) || any(!is.finite(.prior)))) {
    rlang::abort(".prior must be a finite numeric scalar or vector.")
  }
  args <- list(...)
  if (".num_walks" %in% names(args)) {
    rlang::abort(".num_walks is selected automatically.")
  }
  if (".dimensions" %in% names(args) &&
      (!finite_scalar(args$.dimensions) || !args$.dimensions %in% 1:3)) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  if (".initial_value" %in% names(args) && !finite_scalar(args$.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }

  # Convert inputs to appropriate types
  num_steps <- as.integer(.n)
  pilot_walks <- as.integer(.pilot_walks)
  max_walks <- as.integer(.max_walks)
  se_target <- as.numeric(.se_target)
  safety_factor <- as.numeric(.gamma)

  # Generate in batches so the underlying generator can vectorize its draws.
  generate_batch <- function(count) {
    batch_args <- c(list(.num_walks = count, .n = num_steps), args)
    batch <- do.call(.walk_fn, batch_args, quote = TRUE)
    if (!is.data.frame(batch) ||
        !all(c("walk_number", "step_number", "y") %in% names(batch)) ||
        anyNA(batch$walk_number) || !is.numeric(batch$step_number) ||
        anyNA(batch$step_number) ||
        length(unique(batch$walk_number)) != count) {
      rlang::abort(".walk_fn must return walk_number, step_number and y for each walk.")
    }
    batch
  }
  pilot <- generate_batch(pilot_walks)
  .dimensions <- args$.dimensions %||% length(intersect(names(pilot), c("x", "y", "z")))
  initial_value <- args$.initial_value %||% attr(pilot, "initial_value") %||% 0
  if (!finite_scalar(initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  initial_value <- as.numeric(initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  periods <- nrow(pilot) / pilot_walks
  if (!is.null(.prior) && !length(.prior) %in% c(1, periods)) {
    rlang::abort(".prior must have length one or one value per returned step.")
  }

  # Build one walk from its generated values, preserving the original axes.
  single_walk <- function(rows, walk_id, batch) {
    rows <- rows[order(batch$step_number[rows])]
    if (length(rows) != periods || !all(batch$step_number[rows] == seq_len(periods))) {
      rlang::abort(".walk_fn must return consecutive steps from one for every walk.")
    }
    values <- purrr::map(dim_names, function(axis) batch[[axis]][rows])
    rand_walk_column_names(values, dim_names, walk_id, periods)
  }
  build_walks <- function(batch, offset) {
    axes <- intersect(names(batch), c("x", "y", "z"))
    if (!setequal(axes, dim_names) ||
        !all(vapply(batch[axes], function(x) is.numeric(x) && all(is.finite(x)), logical(1)))) {
      rlang::abort(".walk_fn must return finite numeric values for the requested axes.")
    }
    ids <- match(batch$walk_number, unique(batch$walk_number))
    groups <- split(seq_len(nrow(batch)), ids)
    purrr::map2(groups, offset + seq_along(groups), single_walk, batch = batch) |>
      dplyr::bind_rows()
  }
  res <- build_walks(pilot, 0L)

  # Size the second batch using the last observed y of each pilot walk.
  terminal_y <- res$y[res$step_number == periods]
  # Scale by a power of two so the variance stays representable at both
  # extremes without rounding away small differences between nearby endpoints.
  magnitude <- max(abs(terminal_y), .Machine$double.xmin)
  scale <- 2^min(floor(log2(magnitude)), .Machine$double.max.exp - 1L)
  scaled_var <- stats::var(terminal_y / scale)
  scaled_target <- se_target / scale
  required <- if (scaled_var == 0) 0 else {
    ceiling((scaled_var / scaled_target) * (safety_factor / scaled_target))
  }
  num_walks <- as.integer(min(max_walks, max(pilot_walks, required)))
  if (num_walks > pilot_walks) {
    if (".seed" %in% names(args)) {
      args[".seed"] <- list(NULL)
    }
    extra <- generate_batch(num_walks - pilot_walks)
    res <- dplyr::bind_rows(res, build_walks(extra, pilot_walks))
  }
  res$walk_number <- factor(res$walk_number, levels = seq_len(num_walks))

  # Compute all cumulative statistics in a single grouped operation
  cum_exprs <- list()
  for (col in dim_names) {
    cum_exprs[[paste0("cum_sum_", col)]] <- rlang::expr(!!initial_value + cumsum(!!rlang::sym(col)))
    cum_exprs[[paste0("cum_prod_", col)]] <- if (initial_value == 0) 0 else {
      rlang::expr(!!initial_value * cumprod(1 + !!rlang::sym(col)))
    }
    cum_exprs[[paste0("cum_min_", col)]] <- rlang::expr(!!initial_value + cummin(!!rlang::sym(col)))
    cum_exprs[[paste0("cum_max_", col)]] <- rlang::expr(!!initial_value + cummax(!!rlang::sym(col)))
    cum_exprs[[paste0("cum_mean_", col)]] <- rlang::expr(!!initial_value + cmean(!!rlang::sym(col)))
  }
  if (!is.null(.prior)) {
    for (col in dim_names) {
      cum_exprs[[paste0("residual_", col)]] <- rlang::expr(!!rlang::sym(col) - !!.prior)
    }
  }
  res <- res |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  # Add attributes
  for (key in c("samp", "samp_size", "replace")) {
    attr(res, key) <- attr(pilot, key, exact = TRUE)
  }
  attr(res, "n") <- num_steps
  attr(res, "num_walks") <- num_walks
  attr(res, "periods") <- as.integer(periods)
  attr(res, "dimensions") <- as.integer(.dimensions)
  attr(res, "initial_value") <- initial_value
  attr(res, "fns") <- "adaptive_walk"
  attr(res, "source_fns") <- attr(pilot, "fns", exact = TRUE)
  attr(res, "adaptive_n_walks") <- num_walks
  attr(res, "estimated_se") <- scale * sqrt(scaled_var / num_walks)
  res
}
