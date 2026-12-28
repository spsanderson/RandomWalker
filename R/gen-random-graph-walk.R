#' Simulate Random Walks on a Weighted Graph
#'
#' @family Generator Functions
#' @family Discrete Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Generate independent sequences of node visits from a weighted adjacency
#' matrix in one, two, or three dimensions.
#'
#' @details
#' Each axis starts at `.start_node` and follows its own path on the same
#' graph. At each step a neighbor is chosen in proportion to the outgoing
#' weights. A node without outgoing edges retains the walk. The first row
#' records the node reached after the first transition.
#'
#' Use [rw_escape_prob()] to calculate exact one-step crossing probabilities
#' and [greedy_escape_edge()] to suggest a link before simulating a new path.
#' Node indices are labels. Their cumulative statistics depend on the node
#' numbering and do not measure distances or crossing probabilities.
#'
#' @param .adj_mat Nonempty square numeric matrix of finite, nonnegative
#'   edge weights from row nodes to column nodes. The default `matrix(1, 2, 2)`
#'   gives each of two nodes an equal chance of staying or switching nodes.
#' @param .num_walks Positive integer number of walks. Default is 25.
#' @param .n Positive integer number of transitions per walk. Default is 100.
#' @param .start_node One-based index of the starting node. Default is 1.
#' @param .initial_value Finite initial value for cumulative statistics only.
#'   Default is 0.
#' @param .dimensions Number of independent axes (1, 2, or 3). Default is 1.
#'
#' @return An ungrouped tibble with factor `walk_number`, integer `step_number`,
#'   and visited node indices in `y` (1D), `x` and `y` (2D), or `x`, `y`,
#'   and `z` (3D) according to `.dimensions`.
#'
#'   Each axis has per-walk running statistics. For example, `cum_sum_y`,
#'   `cum_min_y`, `cum_max_y`, and `cum_mean_y` add `.initial_value` to the
#'   running sum, minimum, maximum, and mean of `y`. The product `cum_prod_y`
#'   starts at `.initial_value` and multiplies by `1 + y` at each step.
#'
#' @inherit rw_escape_prob references
#' @examples
#' set.seed(342)
#' head(random_graph_walk())
#'
#' graph <- rbind(c(0, 2, 1), c(1, 0, 0), c(0, 1, 0))
#' set.seed(342)
#' random_graph_walk(graph, .num_walks = 2, .n = 5, .dimensions = 2)
#'
#' @name random_graph_walk
NULL

#' @rdname random_graph_walk
#' @export
random_graph_walk <- function(.adj_mat = matrix(1, 2, 2), .num_walks = 25,
                              .n = 100, .start_node = 1, .initial_value = 0,
                              .dimensions = 1) {
  # Checks
  check_adjacency(.adj_mat)
  counts <- list(.num_walks = .num_walks, .n = .n, .start_node = .start_node)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) ||
        value < 1 || value > .Machine$integer.max || value != floor(value)) {
      rlang::abort(paste(argument, "must be a positive integer."))
    }
  }
  if (.start_node > nrow(.adj_mat)) {
    rlang::abort(".start_node must index a row of .adj_mat.")
  }
  if (!is.numeric(.initial_value) || length(.initial_value) != 1L ||
      !is.finite(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!is.numeric(.dimensions) || length(.dimensions) != 1L || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n)
  start_node <- as.integer(.start_node)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  # Cache the cumulative probabilities of outgoing edges once per node.
  graph <- graph_weights(.adj_mat)
  transitions <- purrr::map(seq_len(nrow(.adj_mat)), function(node) {
    weights <- graph$weights[node, ]
    targets <- which(weights > 0)
    if (!length(targets)) return(list(targets = node, breaks = numeric()))
    totals <- cumsum(as.numeric(weights[targets]))
    list(targets = targets, breaks = totals[-length(totals)] / graph$degree[node])
  })

  # Draw uniforms in bulk. Only the state updates depend on previous steps.
  single_graph_walk <- function(walk_id, num_steps) {
    walks_per_dim <- purrr::map(dim_names, function(axis) {
      draws <- stats::runif(num_steps)
      node <- start_node
      path <- integer(num_steps)
      for (step in seq_len(num_steps)) {
        outgoing <- transitions[[node]]
        node <- outgoing$targets[1L + findInterval(draws[step], outgoing$breaks)]
        path[step] <- node
      }
      path
    })
    rand_walk_column_names(walks_per_dim, dim_names, walk_id, num_steps)
  }

  walks <- purrr::map(seq_len(num_walks), ~ single_graph_walk(.x, num_steps))

  # Compute all cumulative statistics in a single grouped operation.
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
                   fns = "random_graph_walk", dimensions = as.integer(.dimensions),
                   start_node = start_node, initial_value = initial_value)
  attributes(result) <- c(attributes(result), metadata)
  result
}
