#' Generate Elephant Random Walks
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate discrete random walks in one, two, or three dimensions. Each
#' axis uses the full history of its own steps to choose the next step.
#'
#' @details
#' On each axis, the first step is +1 with probability `.initial_bias` and
#' -1 otherwise. For every later step, the walker selects one of its earlier
#' steps uniformly, copies its sign with probability `.memory_prob`, and
#' reverses its sign otherwise.
#'
#' In two or three dimensions, each axis runs an independent elephant random
#' walk with the same parameters. Every row updates every axis. The first
#' row records the position after the first move from `.initial_value`.
#'
#' @param .num_walks Positive integer number of independent walks. Default is 10.
#' @param .n Positive integer number of steps per walk. Default is 200.
#' @param .memory_prob Probability of copying the selected past step. A number
#'   from 0 to 1. Default is 0.85.
#' @param .initial_bias Probability that the first step is +1. A number
#'   from 0 to 1. Default is 0.5.
#' @param .initial_value Finite starting position on each axis. Default is 0.
#' @param .dimensions Number of dimensions (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with a factor `walk_number` and an integer
#'   `step_number`. In one dimension, `step` is the increment and `y` is the
#'   position. In two dimensions, increments are `step_x` and `step_y` and
#'   positions are `x` and `y`. In three dimensions, the tibble also includes
#'   `step_z` and `z`. Each position is the starting value plus the cumulative
#'   sum of increments for its axis. Attributes record the generator name,
#'   dimensions, and simulation parameters.
#'
#' @examples
#' set.seed(326)
#' head(random_elephant_walk(.num_walks = 2, .n = 10))
#'
#' walks <- random_elephant_walk(.num_walks = 2, .n = 25, .initial_value = 30,
#'                               .dimensions = 3)
#' summarize_walks(walks, z, walk_number)
#' if (requireNamespace("ggplot2", quietly = TRUE)) {
#'   visualize_walks(walks, .pluck = c("x", "y", "z"))
#' }
#'
#' @name random_elephant_walk
NULL

#' @rdname random_elephant_walk
#' @export
random_elephant_walk <- function(.num_walks = 10, .n = 200,
                                 .memory_prob = 0.85, .initial_bias = 0.5,
                                 .initial_value = 0, .dimensions = 1) {
  counts <- list(.num_walks = .num_walks, .n = .n)
  purrr::iwalk(counts, function(count, argument) {
    if (!is.numeric(count) || length(count) != 1L || !is.finite(count) ||
        count < 1 || count > .Machine$integer.max || count != floor(count)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  })

  probabilities <- list(.memory_prob = .memory_prob, .initial_bias = .initial_bias)
  purrr::iwalk(probabilities, function(probability, argument) {
    if (!is.numeric(probability) || length(probability) != 1L ||
        !is.finite(probability) || probability < 0 || probability > 1) {
      rlang::abort(paste(argument, "must be a number between 0 and 1."))
    }
  })

  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L ||
      !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  axes <- switch(.dimensions, "y", c("x", "y"), c("x", "y", "z"))
  step_names <- if (.dimensions == 1L) "step" else paste0("step_", axes)
  walk_ids <- seq_len(.num_walks)
  step_ids <- seq_len(.n)
  num_series <- as.double(.num_walks) * length(axes)
  steps <- matrix(0L, nrow = .n, ncol = num_series)
  steps[1L, ] <- dplyr::if_else(stats::runif(num_series) < .initial_bias, 1L, -1L)

  # Each column stores one history. Update all histories at each time step.
  offsets <- as.double(seq_len(num_series) - 1L) * .n
  for (step_index in step_ids[-1L]) {
    previous <- offsets + sample.int(step_index - 1L, num_series, replace = TRUE)
    copy_sign <- dplyr::if_else(stats::runif(num_series) < .memory_prob, 1L, -1L)
    steps[step_index, ] <- copy_sign * steps[previous]
  }

  step_columns <- purrr::map(seq_along(axes), function(axis) {
    columns <- (axis - 1L) * .num_walks + walk_ids
    as.vector(steps[, columns, drop = FALSE])
  }) |>
    stats::setNames(step_names)
  position_columns <- stats::setNames(step_names, axes)

  result <- dplyr::tibble(
    walk_number = factor(rep(walk_ids, each = .n), levels = walk_ids),
    step_number = rep(step_ids, times = .num_walks),
    !!!step_columns
  ) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(dplyr::across(dplyr::all_of(position_columns),
                               ~ .initial_value + cumsum(.x))) |>
    dplyr::ungroup()

  structure(result,
            n = as.integer(.n), num_walks = as.integer(.num_walks),
            periods = as.integer(.n), dimensions = as.integer(.dimensions),
            fns = "random_elephant_walk", memory_prob = .memory_prob,
            initial_bias = .initial_bias, initial_value = .initial_value)
}
