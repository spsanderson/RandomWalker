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
#' @return A tibble with factor column `walk_number`, integer column
#'   `step_number`, displacements `x` and `y`, and positions `cum_sum_x`
#'   and `cum_sum_y`. Attributes include the input parameters, the generator
#'   name, and the number of dimensions.
#'
#' @examples
#' set.seed(123)
#' walks <- chiral_random_walk(.num_walks = 2, .n = 10)
#' head(walks)
#' visualize_walks(walks, .pluck = c("cum_sum_x", "cum_sum_y"))
#'
#' @name chiral_random_walk
NULL

#' @rdname chiral_random_walk
#' @export
chiral_random_walk <- function(.num_walks = 3, .n = 200, .step_length = 1,
                               .q_forward = 0.3, .q_right = 0.4,
                               .q_left = 0.05, .q_back = 0.05, .q_mix = 0.2) {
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
  direction_x <- c(1, 0, -1, 0) * .step_length
  direction_y <- c(0, -1, 0, 1) * .step_length

  walks <- lapply(seq_len(num_walks), function(walk) {
    initial_heading <- sample.int(4L, 1L) - 1L
    turns <- sample.int(4L, n - 1L, replace = TRUE, prob = probabilities) - 1L
    heading <- (initial_heading + cumsum(as.double(turns))) %% 4 + 1L
    x <- c(0, direction_x[heading])
    y <- c(0, direction_y[heading])

    dplyr::tibble(
      walk_number = walk,
      step_number = seq_len(n),
      x = x,
      y = y,
      cum_sum_x = cumsum(x),
      cum_sum_y = cumsum(y)
    )
  })

  result <- dplyr::bind_rows(walks)
  result$walk_number <- factor(result$walk_number, levels = seq_len(num_walks))
  metadata <- c(list(n = n, num_walks = num_walks, periods = n,
                     fns = "chiral_random_walk", dimensions = 2L,
                     step_length = .step_length), weights)
  attributes(result) <- c(attributes(result), metadata)
  result
}
