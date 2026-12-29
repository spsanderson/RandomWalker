#' Once-Reinforced Random Walks on Integer Lattices
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate nearest-neighbor walks on an integer lattice and track the
#' distance from the origin and the number of returns to previously visited
#' sites along each path.
#'
#' @details
#' Each path starts at the origin in the first row. At each subsequent step,
#' the walker chooses one of the `2 * .dim` neighbors with probability
#' proportional to the weight of its edge. An edge starts with weight 1.
#' Its first crossing sets its weight to `1 + .reinforce` in both directions.
#' Later crossings leave the weight unchanged. Set `.reinforce = 0` for a
#' simple symmetric random walk.
#'
#' Use `.dim` to change the lattice itself. Use `.dimensions` to return
#' multiple independent distance series per walk. For example, with
#' `.dim = 4` and `.dimensions = 2`, both `x` and `y` measure Euclidean
#' distance on separate four-dimensional lattices. Each path keeps its
#' own history of crossed edges and visited sites.
#'
#' @param .num_walks Positive integer number of walks. Default is 5.
#' @param .n Positive integer number of rows per walk, including the origin.
#'   Default is 200.
#' @param .dim Positive integer lattice dimension. Default is `4L`.
#' @param .reinforce Finite nonnegative weight added to an edge on its first
#'   crossing. Default is 0.2.
#' @param .initial_value Finite starting value for cumulative statistics only.
#'   Default is 0.
#' @param .dimensions Number of independent distance series per walk
#'   (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and distances in `y` (1D), `x` and `y` (2D), or `x`, `y`, and `z` (3D)
#'   according to `.dimensions`. Attributes record the simulation parameters.
#'
#'   `cum_revisits` counts arrivals at any previously visited site, including
#'   returns to the origin. The count starts at zero. For multiple series,
#'   each count has an axis suffix, such as `cum_revisits_x` and `cum_revisits_y`.
#'
#'   Each axis has five per-walk cumulative statistics. For example,
#'   `cum_sum_y`, `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value`
#'   to the running sum, minimum, maximum, and mean of `y`. The product
#'   `cum_prod_y` starts at `.initial_value` and multiplies by `1 + y` per row.
#'
#' @references
#' Collevecchio, A., & Tarrès, P. (2026).
#' *Transience and diffusion for once-reinforced random walk on periodic lattices*.
#' arXiv:2612.32408. \doi{10.48550/arXiv.2612.32408}
#'
#' @examples
#' set.seed(345)
#' once_reinforced_walk(.num_walks = 1, .n = 8, .dim = 4, .reinforce = 0.2)
#'
#' # Compare the revisit counts of two independent paths on the square lattice.
#' paths <- once_reinforced_walk(1, 100, .dim = 2, .dimensions = 2)
#' tail(paths[c("step_number", "cum_revisits_x", "cum_revisits_y")])
#'
#' @name once_reinforced_walk
NULL

#' @rdname once_reinforced_walk
#' @export
once_reinforced_walk <- function(.num_walks = 5, .n = 200, .dim = 4L,
                                 .reinforce = 0.2, .initial_value = 0, .dimensions = 1) {
  # Checks
  finite_scalar <- function(x) {
    is.numeric(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
  }
  counts <- list(.num_walks = .num_walks, .n = .n, .dim = .dim)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!finite_scalar(value) || value < 1 || value > .Machine$integer.max ||
        value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  if (.dim > .Machine$integer.max %/% 2L) {
    rlang::abort(".dim is too large to index both directions on each axis.")
  }
  if (!finite_scalar(.reinforce) || .reinforce < 0) {
    rlang::abort(".reinforce must be a finite nonnegative number.")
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
  lattice_dim <- as.integer(.dim)
  reinforce <- as.numeric(.reinforce)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))
  revisit_names <- if (.dimensions == 1) "cum_revisits" else paste0("cum_revisits_", dim_names)

  generate_axis <- function() {
    position <- integer(lattice_dim)
    sites <- new.env(parent = emptyenv())
    # Fixed-length site keys also work when coordinate strings exceed R's name limit.
    here <- rlang::hash(position)
    sites[[here]] <- integer()
    distance <- numeric(num_steps)
    revisits <- integer(num_steps)
    n_moves <- 2L * lattice_dim
    for (i in seq_len(num_steps - 1L)) {
      crossed <- sites[[here]]
      weights <- rep(1, n_moves)
      weights[crossed] <- 1 + reinforce
      move <- sample.int(n_moves, 1L, prob = weights)
      axis <- (move + 1L) %/% 2L
      direction <- if (move %% 2L) -1L else 1L
      position[axis] <- position[axis] + direction
      there <- rlang::hash(position)
      previous <- sites[[there]]
      revisits[i + 1L] <- revisits[i] + !is.null(previous)

      # Record both directions only on the first crossing of this edge.
      if (!move %in% crossed) {
        sites[[here]] <- c(crossed, move)
        sites[[there]] <- c(previous, move - direction)
      }
      here <- there
      distance[i + 1L] <- sqrt(sum(position^2))
    }
    list(distance = distance, revisits = revisits)
  }

  # Generate a single walk with independent lattice paths per output axis.
  single_once_reinforced_walk <- function(walk_id) {
    paths <- purrr::map(dim_names, ~ generate_axis())
    values <- purrr::map(paths, "distance")
    result <- rand_walk_column_names(values, dim_names, walk_id, num_steps)
    result[revisit_names] <- purrr::map(paths, "revisits")
    result
  }

  walks <- purrr::map(seq_len(num_walks), single_once_reinforced_walk)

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

  # Add attributes
  metadata <- list(n = num_steps, num_walks = num_walks, periods = num_steps,
                   fns = "once_reinforced_walk", dimensions = as.integer(.dimensions),
                   lattice_dim = lattice_dim, reinforce = reinforce,
                   initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
