#' Generate Chiral and Persistent Lattice Walks
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description Simulates walks on a square lattice with weighted turns
#' relative to the current heading.
#'
#' @details Each walk starts at the origin with a uniformly random heading.
#' The first row records the origin. From the second row onward, the walker
#' draws a turn relative to its heading, updates the heading, and moves one
#' step. The weights are normalized, and the mixing weight is split equally
#' among the four turns. Left and right are counterclockwise and clockwise,
#' respectively, with positive y pointing north.
#'
#' @param .num_walks Positive integer number of independent walks.
#' @param .n Positive integer number of rows per walk, including the origin.
#' @param .step_length Positive finite length of each move.
#' @param .q_forward,.q_right,.q_left,.q_back,.q_mix Finite nonnegative
#'   weights for moving straight, turning right, turning left, reversing,
#'   and choosing a turn uniformly. At least one weight must be positive.
#'
#' @param .samp Logical. Sample from a pool of turns if TRUE. Default is TRUE.
#' @param .replace Logical. Sample turns with replacement if TRUE. Default is TRUE.
#' @param .sample_size Proportion of `.n` rows to keep when sampling, from 0 to
#'   1, rounded to the nearest integer. Default is 0.8.
#' @param .dimensions Number of output dimensions (1, 2, or 3). Default is 1.
#'
#' @return A tibble with factor column `walk_number` and integer column
#'   `step_number`. Displacements are in `y` for one dimension, `x` and
#'   `y` for two dimensions, and `x`, `y`, and `z` for three dimensions.
#'   Each axis includes cumulative sum, product, minimum, maximum, and mean
#'   columns with the same names and formulas as [random_beta_walk()] with
#'   an initial value of zero. Attributes include the generator parameters,
#'   the rounded sample size (`samp_size`), and the rows per walk (`periods`).
#'
#' @examples
#' set.seed(123)
#' head(random_chiral_walk())
#' walks <- random_chiral_walk(.num_walks = 2, .n = 10, .dimensions = 2)
#' visualize_walks(walks, .pluck = c("cum_sum_x", "cum_sum_y"))
#' summarize_walks(walks, cum_prod_x, walk_number)
#'
#' @name random_chiral_walk
NULL

#' @rdname random_chiral_walk
#' @export
random_chiral_walk <- function(.num_walks = 3, .n = 200, .step_length = 1,
                               .q_forward = 0.3, .q_right = 0.4,
                               .q_left = 0.05, .q_back = 0.05, .q_mix = 0.2,
                               .samp = TRUE, .replace = TRUE,
                               .sample_size = 0.8, .dimensions = 1) {
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value > .Machine$integer.max || value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  if (!is.numeric(.step_length) || length(.step_length) != 1L ||
      !is.finite(.step_length) || .step_length <= 0) {
    rlang::abort(".step_length must be a positive finite number.")
  }

  flags <- list(.samp = .samp, .replace = .replace)
  for (argument in names(flags)) {
    value <- flags[[argument]]
    if (!is.logical(value) || length(value) != 1L || is.na(value)) {
      rlang::abort(paste(argument, "must be TRUE or FALSE."))
    }
  }
  if (!is.numeric(.sample_size) || length(.sample_size) != 1L ||
      !is.finite(.sample_size) || .sample_size < 0 || .sample_size > 1) {
    rlang::abort(".sample_size must be a number between 0 and 1.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L ||
      !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  weights <- list(q_forward = .q_forward, q_right = .q_right, q_back = .q_back,
                  q_left = .q_left, q_mix = .q_mix)
  for (argument in names(weights)) {
    weight <- weights[[argument]]
    if (!is.numeric(weight) || length(weight) != 1L ||
        !is.finite(weight) || weight < 0) {
      rlang::abort(paste0(".", argument, " must be a finite nonnegative number."))
    }
  }
  turn_weights <- unlist(weights, use.names = FALSE)
  if (max(turn_weights) == 0) {
    rlang::abort("At least one turn weight must be positive.")
  }
  turn_weights <- turn_weights / max(turn_weights)
  probabilities <- turn_weights[1:4] + turn_weights[5] / 4

  num_walks <- as.integer(.num_walks)
  n <- as.integer(.n)
  samp_size <- as.integer(round(.sample_size * n))
  periods <- if (.samp) samp_size else n
  dim_names <- switch(.dimensions, "y", c("x", "y"), c("x", "y", "z"))
  direction_x <- c(1, 0, -1, 0) * .step_length
  direction_y <- c(0, -1, 0, 1) * .step_length

  # Sample turns before computing headings so every move follows the lattice.
  generate_walk <- function(walk) {
    initial_heading <- sample.int(4L, 1L) - 1L
    turns <- sample.int(4L, n - 1L, replace = TRUE, prob = probabilities) - 1L
    if (.samp) {
      indices <- sample.int(length(turns), max(0L, periods - 1L),
                            replace = .replace)
      turns <- turns[indices]
    }
    heading <- (initial_heading + cumsum(as.double(turns))) %% 4 + 1L
    steps <- seq_len(periods)
    axes <- list(x = c(0, direction_x[heading])[steps],
                 y = c(0, direction_y[heading])[steps],
                 z = numeric(periods))

    dplyr::tibble(
      walk_number = rep(walk, periods),
      step_number = steps,
      !!!axes[dim_names]
    )
  }

  result <- dplyr::bind_rows(lapply(seq_len(num_walks), generate_walk))
  result$walk_number <- factor(result$walk_number, levels = seq_len(num_walks))

  # Use the same cumulative statistics and column order as random_beta_walk().
  cumulative <- list()
  for (axis in dim_names) {
    column <- rlang::sym(axis)
    cumulative[[paste0("cum_sum_", axis)]] <- rlang::expr(cumsum(!!column))
    cumulative[[paste0("cum_prod_", axis)]] <- rlang::expr(rep(0, length(!!column)))
    cumulative[[paste0("cum_min_", axis)]] <- rlang::expr(cummin(!!column))
    cumulative[[paste0("cum_max_", axis)]] <- rlang::expr(cummax(!!column))
    cumulative[[paste0("cum_mean_", axis)]] <- rlang::expr(cmean(!!column))
  }
  result <- result |>
    dplyr::group_by(walk_number) |>
    dplyr::mutate(!!!cumulative) |>
    dplyr::ungroup()

  metadata <- c(list(n = n, num_walks = num_walks, periods = periods,
                     fns = "random_chiral_walk", dimensions = .dimensions,
                     initial_value = 0, step_length = .step_length,
                     samp = .samp, replace = .replace,
                     sample_size = .sample_size, samp_size = samp_size), weights)
  attributes(result) <- c(attributes(result), metadata)
  result
}
