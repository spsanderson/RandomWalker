library(RandomWalker)

# Average node probabilities, counting the isolated second node as zero.
adj <- rbind(c(2, 0, 1, 1), c(0, 0, 0, 0), c(1, 2, 0, 1), c(0, 0, 2, 0))
escape <- rw_escape_prob(adj, 1:2, 3:4)
stopifnot(identical(escape, dplyr::tibble(
  escape_r_to_b = 1/4, escape_b_to_r = 3/8, mean_escape = 5/16
)))

# Compare a directed unit insertion with recomputing the group average.
check_best_edge <- function(graph, r, b) {
  candidates <- expand.grid(to = b, from = r)
  candidates <- candidates[graph[cbind(candidates$from, candidates$to)] == 0, ]
  before <- rw_escape_prob(graph, r, b)$escape_r_to_b
  gains <- vapply(seq_len(nrow(candidates)), function(i) {
    graph[candidates$from[i], candidates$to[i]] <- 1
    (rw_escape_prob(graph, r, b)$escape_r_to_b - before) * length(r)
  }, numeric(1))
  best <- which.max(gains)
  edge <- greedy_escape_edge(graph, r, b)
  stopifnot(isTRUE(all.equal(edge, dplyr::tibble(
    from = candidates$from[best], to = candidates$to[best], gain_r_to_b = gains[best]
  ))))
}
check_best_edge(adj, 1:2, 4:3)
check_best_edge(diag(4), 2:1, 4:3)
check_best_edge(rbind(c(4, 0, 0, 2), c(1, 0, 3, 0), adj[3:4, ]), 1:2, 3:4)

# A saturated row is ineligible even if it would have the largest gain.
saturated <- rbind(c(1, 0, 0.1, 0.1), c(10, 0, 0, 0), adj[3:4, ])
check_best_edge(saturated, 1:2, 3:4)
stopifnot(identical(greedy_escape_edge(saturated, 1, 3:4),
                    dplyr::tibble(from = NA_integer_, to = NA_integer_, gain_r_to_b = -Inf)))

# Reject malformed graphs and ambiguous node groups before indexing.
for (helper in list(rw_escape_prob, greedy_escape_edge)) {
  rejects <- function(graph, r, b, argument) {
    message <- tryCatch({ helper(graph, r, b); "" }, error = conditionMessage)
    stopifnot(grepl(argument, message, fixed = TRUE))
  }
  for (invalid in list(1:4, matrix(1, 2, 3), matrix("a"), matrix(numeric(), 0, 0),
                       -adj, adj + NA_real_, adj + Inf)) {
    rejects(invalid, 1, 2, ".adj_mat")
  }
  for (invalid in list(NULL, integer(), 0, -1, 5, 1.5, NA, Inf, "1", c(1, 1), matrix(1))) {
    rejects(adj, invalid, 3, ".group_r")
    rejects(adj, 3, invalid, ".group_b")
  }
  rejects(adj, 1:2, 2:3, "disjoint")
}

# Finite edge weights can overflow a row sum. A unit link still has a
# representable marginal gain even when subtracting two probabilities loses it.
large <- rbind(c(1e308, 1e308, 0), c(1, 0, 0), c(0, 0, 0))
stopifnot(rw_escape_prob(large, 1, 2:3)$escape_r_to_b == 0.5,
          isTRUE(all.equal(greedy_escape_edge(large, 1, 2:3)$gain_r_to_b * 1e308, 0.25)))
