#' Measure One-Step Escape Between Two Groups of Nodes
#'
#' @family Statistic Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Compute the probability of moving from group R to group B in one step
#' and the probability of moving in the reverse direction.
#'
#' @details
#' Each starting node in a group has equal probability. At that node, the
#' probability of crossing is the weight leading to the opposite group divided
#' by the total outgoing weight. A node with no outgoing weight stays in place,
#' so its crossing probability is zero. Groups can leave nodes unassigned.
#' Edges to those nodes and self-loops still count toward total outgoing weight.
#'
#' @param .adj_mat Nonempty square numeric adjacency matrix with finite,
#'   nonnegative weights. Entry `[i, j]` gives the weight from node `i` to
#'   node `j`. Symmetric matrices represent undirected graphs.
#' @param .group_r Nonempty vector of distinct one-based node indices in R.
#' @param .group_b Nonempty vector of distinct one-based node indices in B,
#'   disjoint from `.group_r`.
#'
#' @return A one-row tibble with the two group averages `escape_r_to_b`
#'   and `escape_b_to_r`, and their equally weighted mean `mean_escape`.
#'
#' @references
#' Gionis, A., Mazzetto, A., & Sarpe, I. (2026).
#' *Optimizing Expected Random-Walk Escape via Link Insertions*.
#' \doi{10.1145/3862868.3871297}. \url{https://arxiv.org/abs/2612.26490}
#'
#' @seealso [greedy_escape_edge()], [random_graph_walk()]
#' @examples
#' graph <- rbind(c(0, 2, 1), c(1, 0, 0), c(0, 1, 0))
#' rw_escape_prob(graph, 1:2, 3)
#'
#' @name rw_escape_prob
NULL

#' @rdname rw_escape_prob
#' @export
rw_escape_prob <- function(.adj_mat = rbind(c(0, 2, 1), c(1, 0, 0), c(0, 1, 0)),
                           .group_r = 1:2, .group_b = 3) {
  # Checks
  check_escape_groups(.adj_mat, .group_r, .group_b)

  # Convert inputs to appropriate types
  group_r <- as.integer(.group_r)
  group_b <- as.integer(.group_b)

  graph <- graph_weights(.adj_mat)
  graph$degree[graph$degree == 0] <- 1
  crossing <- function(from, to) {
    mean(rowSums(graph$weights[from, to, drop = FALSE]) / graph$degree[from])
  }

  escape_r_to_b <- crossing(group_r, group_b)
  escape_b_to_r <- crossing(group_b, group_r)
  dplyr::tibble(
    escape_r_to_b = escape_r_to_b,
    escape_b_to_r = escape_b_to_r,
    mean_escape = (escape_r_to_b + escape_b_to_r) / 2
  )
}

#' Suggest a Directed Edge to Increase One-Step Escape
#'
#' @family Utility Functions
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Find a missing unit-weight link from R to B that maximizes the increase
#' in the one-step probability of crossing from R to B.
#'
#' @details
#' All missing targets in B yield the same gain for a given source. For
#' outgoing weight `d` and weight `b` leading to B, the source gains
#' `(b + 1) / (d + 1) - b / d`. An isolated source gains one. Ties follow
#' the supplied order of `.group_r` and then `.group_b`.
#'
#' The suggestion leaves the input unchanged. Inserting the directed edge
#' increases `escape_r_to_b` by `gain_r_to_b / length(.group_r)`. Adding
#' a reverse edge would also affect escape from B and is outside this score.
#'
#' @inheritParams rw_escape_prob
#' @return A one-row tibble with node indices `from` and `to` and the
#'   source node's probability increase `gain_r_to_b`. If every R-to-B
#'   edge exists, both indices are `NA_integer_` and the gain is `-Inf`.
#'
#' @inherit rw_escape_prob references
#' @seealso [rw_escape_prob()], [random_graph_walk()]
#' @examples
#' graph <- rbind(c(0, 2, 1), c(1, 0, 0), c(0, 1, 0))
#' rw_escape_prob(graph, 1:2, 3)
#' edge <- greedy_escape_edge(graph, 1:2, 3)
#' graph[edge$from, edge$to] <- 1
#' rw_escape_prob(graph, 1:2, 3)
#' set.seed(342)
#' random_graph_walk(graph, .num_walks = 2, .n = 5, .start_node = edge$from)
#'
#' @name greedy_escape_edge
NULL

#' @rdname greedy_escape_edge
#' @export
greedy_escape_edge <- function(.adj_mat, .group_r, .group_b) {
  # Checks
  check_escape_groups(.adj_mat, .group_r, .group_b)

  # Convert inputs to appropriate types
  group_r <- as.integer(.group_r)
  group_b <- as.integer(.group_b)

  missing <- .adj_mat[group_r, group_b, drop = FALSE] == 0
  sources <- group_r[rowSums(missing) > 0]
  if (!length(sources)) {
    return(dplyr::tibble(from = NA_integer_, to = NA_integer_, gain_r_to_b = -Inf))
  }

  # Every missing target has the same gain for a given source. Use the
  # non-B weight directly to avoid subtracting nearly equal probabilities.
  graph <- graph_weights(.adj_mat[sources, , drop = FALSE])
  outside <- rowSums(graph$weights[, -group_b, drop = FALSE])
  gain <- (outside / graph$degree) * (graph$unit / (graph$degree + graph$unit))
  gain[graph$degree == 0] <- 1
  best <- which.max(gain)
  from <- sources[best]
  to <- group_b[which.max(.adj_mat[from, group_b] == 0)]

  dplyr::tibble(from = from, to = to, gain_r_to_b = gain[best])
}

# Rescale only overflowing rows, including the weight of a proposed unit link.
graph_weights <- function(weights) {
  degree <- rowSums(weights)
  unit <- rep(1, nrow(weights))
  overflow <- is.infinite(degree)
  if (any(overflow)) {
    unit[overflow] <- 1 / .Machine$double.xmax
    weights[overflow, ] <- weights[overflow, , drop = FALSE] / .Machine$double.xmax
    degree[overflow] <- rowSums(weights[overflow, , drop = FALSE])
  }
  list(weights = weights, degree = degree, unit = unit)
}

check_adjacency <- function(.adj_mat) {
  if (!is.matrix(.adj_mat) || !is.numeric(.adj_mat) || !nrow(.adj_mat) ||
      nrow(.adj_mat) != ncol(.adj_mat) || any(!is.finite(.adj_mat)) ||
      any(.adj_mat < 0)) {
    rlang::abort(".adj_mat must be a nonempty square matrix of finite nonnegative weights.")
  }
}

check_escape_groups <- function(.adj_mat, .group_r, .group_b) {
  check_adjacency(.adj_mat)
  groups <- list(.group_r = .group_r, .group_b = .group_b)
  for (argument in names(groups)) {
    nodes <- groups[[argument]]
    if (!is.numeric(nodes) || !is.null(dim(nodes)) || !length(nodes) ||
        any(!is.finite(nodes)) || any(nodes != floor(nodes)) ||
        any(nodes < 1 | nodes > nrow(.adj_mat)) || anyDuplicated(nodes)) {
      rlang::abort(paste(argument, "must contain unique, valid node indices."))
    }
  }
  if (any(.group_r %in% .group_b)) {
    rlang::abort(".group_r and .group_b must be disjoint.")
  }
}
