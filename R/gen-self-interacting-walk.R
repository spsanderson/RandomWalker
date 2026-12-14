#' Generate Saturating Self-Interacting Random Walks
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate nearest-neighbor random walks whose next move depends on whether
#' each neighboring site has been visited before.
#'
#' @details
#' The first row contains the starting position. Each subsequent row moves
#' one site left or right along each axis. When exactly one neighbor has
#' been visited, the walk moves toward it with probability `.bias_visited`.
#' When both neighbors have the same visit status, the directions are equally
#' likely, including at the endpoints of the probability range.
#'
#' Values above 0.5 favor revisits, values below 0.5 favor exploration, and
#' 0.5 gives a simple symmetric random walk. Revisits leave the visit status
#' of a site unchanged. In two or three dimensions, each axis follows this
#' one-dimensional model independently with its own visited sites.
#'
#' @param .num_walks Positive integer number of independent walks. Default is 10.
#' @param .n Positive integer number of rows per walk, including the starting
#'   position. Default is 300.
#' @param .bias_visited Probability of moving toward a visited site when the
#'   other neighbor is unvisited. A number from 0 to 1. Default is 0.7.
#' @param .initial_value Finite integer starting position on each axis and
#'   offset for the cumulative statistics. The reachable positions must be
#'   exactly representable as doubles. Default is 0.
#' @param .dimensions Number of independent axes (1, 2, or 3). Default is 1.
#' @param .weight_visited Optional alias for `.bias_visited` from the original
#'   prototype. Supply only one of these arguments. Default is `NULL`.
#'
#' @return An ungrouped tibble with a factor `walk_number`, an integer
#'   `step_number`, and the generated positions in `y` (1D), `x` and `y` (2D), or
#'   `x`, `y`, and `z` (3D) according to `.dimensions`.
#'
#'   Each walk has five cumulative statistics per axis. For example,
#'   `cum_sum_y`, `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value`
#'   to the running sum, minimum, maximum, and mean of the positions in `y`.
#'   `cum_prod_y` is `.initial_value * cumprod(1 + y)` and is zero throughout
#'   when `.initial_value` is zero.
#'
#' @references
#' Brémont, J., Voituriez, R., & Bénichou, O. (2026).
#' *Full Record Statistics of Saturating Self-Interacting Random Walks*.
#' Physical Review Letters, 137, 237102. \doi{10.1103/mrkp-r8dk}
#'
#' @seealso \code{\link{record_age_stats}()} for a summary of times between upper records.
#'
#' @examples
#' set.seed(334)
#' walks <- self_interacting_walk(.num_walks = 2, .n = 20, .bias_visited = 0.3)
#' head(walks)
#' record_age_stats(walks)
#'
#' @name self_interacting_walk
NULL

#' @rdname self_interacting_walk
#' @export
self_interacting_walk <- function(.num_walks = 10, .n = 300,
                                  .bias_visited = 0.7, .initial_value = 0,
                                  .dimensions = 1, .weight_visited = NULL) {
  # Checks
  counts <- list(.num_walks = .num_walks, .n = .n)
  for (argument in names(counts)) {
    count <- counts[[argument]]
    if (!is.numeric(count) || length(count) != 1L || !is.finite(count) ||
        count < 1 || count > .Machine$integer.max || count != floor(count)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }

  if (!is.null(.weight_visited) && !missing(.bias_visited)) {
    rlang::abort("Supply only one of .bias_visited and .weight_visited.")
  }
  bias_argument <- if (is.null(.weight_visited)) ".bias_visited" else ".weight_visited"
  bias <- .weight_visited %||% .bias_visited
  if (!is.numeric(bias) || length(bias) != 1L || !is.finite(bias) ||
      bias < 0 || bias > 1) {
    rlang::abort(paste(bias_argument, "must be between 0 and 1."))
  }
  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value) || .initial_value != floor(.initial_value)) {
    rlang::abort(".initial_value must be a finite integer.")
  }
  if (abs(.initial_value) > 2^.Machine$double.digits - (.n - 1)) {
    rlang::abort(".initial_value is too large in magnitude to represent every step exactly.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L ||
      !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  bias_visited <- as.numeric(bias)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  generate_axis <- function(num_steps) {
    positions <- integer(num_steps)
    draws <- stats::runif(num_steps - 1L)
    current <- leftmost <- rightmost <- 0L

    # Nearest-neighbor moves make the visited sites a contiguous interval.
    for (i in seq_along(draws)) {
      left_seen <- current > leftmost
      right_seen <- current < rightmost
      p_right <- if (left_seen == right_seen) {
        0.5
      } else if (right_seen) {
        bias_visited
      } else {
        1 - bias_visited
      }
      current <- current + if (draws[i] < p_right) 1L else -1L
      positions[i + 1L] <- current
      leftmost <- min(leftmost, current)
      rightmost <- max(rightmost, current)
    }

    initial_value + positions
  }

  # Generate a single walk with an independent visited interval per axis.
  single_self_interacting_walk <- function(walk_id, num_steps) {
    walks_per_dim <- purrr::map(dim_names, ~ generate_axis(num_steps))
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  walks <- purrr::map(seq_len(num_walks), ~ single_self_interacting_walk(.x, num_steps))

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

  res <- dplyr::bind_rows(walks) |>
    dplyr::group_by(.data$walk_number) |>
    dplyr::mutate(!!!cum_exprs) |>
    dplyr::ungroup()

  # Add attributes
  attr(res, "n") <- num_steps
  attr(res, "num_walks") <- num_walks
  attr(res, "periods") <- num_steps
  attr(res, "dimensions") <- as.integer(.dimensions)
  attr(res, "fns") <- "self_interacting_walk"
  attr(res, "bias_visited") <- bias_visited
  attr(res, "initial_value") <- initial_value
  res
}
