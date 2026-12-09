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
#' row contains the first step on each axis.
#'
#' @param .num_walks Positive integer number of independent walks. Default is 25.
#' @param .n Positive integer number of steps per walk. Default is 100.
#' @param .memory_prob Probability of copying the selected past step. A number
#'   from 0 to 1. Default is 0.85.
#' @param .initial_bias Probability that the first step is +1. A number
#'   from 0 to 1. Default is 0.5.
#' @param .initial_value Finite starting position on each axis. Default is 0.
#' @param .dimensions Number of dimensions (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with a factor `walk_number` and an integer
#'   `step_number`. The axis columns contain steps of +1 or -1. These columns
#'   are `y` in one dimension, `x` and `y` in two, and `x`, `y`, and `z` in three.
#'
#'   Each axis has five cumulative statistics per walk. For example, on the
#'   y-axis, `cum_sum_y` gives the position. It adds `.initial_value` to the
#'   running sum of steps. Likewise, `cum_min_y`, `cum_max_y`, and `cum_mean_y`
#'   add `.initial_value` to the running minimum, maximum, and mean of steps.
#'   `cum_prod_y` is `.initial_value * cumprod(1 + y)`.
#'
#' @examples
#' set.seed(123)
#' random_elephant_walk(.num_walks = 2, .n = 10)
#'
#' set.seed(123)
#' random_elephant_walk(.dimensions = 3) |>
#'   head() |>
#'   t()
#'
#' @name random_elephant_walk
NULL

#' @rdname random_elephant_walk
#' @export
random_elephant_walk <- function(.num_walks = 25, .n = 100,
                                 .memory_prob = 0.85, .initial_bias = 0.5,
                                 .initial_value = 0, .dimensions = 1) {

  # Checks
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

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  memory_prob <- as.numeric(.memory_prob)
  initial_bias <- as.numeric(.initial_bias)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  # Generate a single elephant walk with an independent history per axis
  single_elephant_walk <- function(walk_id, num_steps, memory_prob, initial_bias) {
    walks_per_dim <- purrr::map(dim_names, function(dim) {
      steps <- integer(num_steps)
      steps[1L] <- if (stats::runif(1L) < initial_bias) 1L else -1L

      for (i in seq_len(num_steps)[-1L]) {
        previous <- steps[sample.int(i - 1L, 1L)]
        steps[i] <- if (stats::runif(1L) < memory_prob) previous else -previous
      }
      steps
    })

    # Set column names and step numbers
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  # Generate all walks for each dimension
  walks <- purrr::map(
    seq_len(num_walks),
    ~ single_elephant_walk(.x, num_steps, memory_prob, initial_bias)
  )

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

  res <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  # Add attributes
  attr(res, "n") <- num_steps
  attr(res, "num_walks") <- num_walks
  attr(res, "periods") <- num_steps
  attr(res, "dimensions") <- as.integer(.dimensions)
  attr(res, "fns") <- "random_elephant_walk"
  attr(res, "memory_prob") <- memory_prob
  attr(res, "initial_bias") <- initial_bias
  attr(res, "initial_value") <- initial_value

  return(res)
}
