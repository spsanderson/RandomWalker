library(RandomWalker)

set.seed(123)
walks <- ctrw_renewal_walk(.num_walks = 3, .n = 40, .initial_value = 20)
stopifnot(
  inherits(walks, "tbl_df"),
  identical(names(walks), c("walk_number", "step_number", "time_t",
                            "internal_state", "y")),
  identical(levels(walks$walk_number), as.character(1:3)),
  nrow(walks) == 120L,
  identical(attr(walks, "dimensions"), 1L),
  identical(attr(walks, "fns"), "ctrw_renewal_walk"),
  identical(attr(walks, "n"), 40L),
  identical(attr(walks, "periods"), 40L)
)
for (walk in split(walks, walks$walk_number)) {
  stopifnot(
    identical(walk$step_number, 1:40),
    walk$time_t[1] == 0,
    walk$internal_state[1] == 0L,
    walk$y[1] == 20,
    all(diff(walk$time_t) > 0),
    all(abs(diff(walk$y)) == 0.5),
    all(walk$internal_state[-1] == 0L | diff(walk$internal_state) == 1L)
  )
}
stopifnot(nrow(summarize_walks(walks, y, walk_number)) == 3L)
if (requireNamespace("ggplot2", quietly = TRUE)) {
  plotted <- visualize_walks(walks, .pluck = "y")
  stopifnot(identical(ggplot2::ggplot_build(plotted)$data[[1]]$y, walks$y))
}

start_only <- ctrw_renewal_walk(.num_walks = 2, .n = 1, .initial_value = -3)
stopifnot(
  identical(start_only$step_number, c(1L, 1L)),
  identical(start_only$internal_state, c(0L, 0L)),
  identical(start_only$time_t, c(0, 0)),
  identical(start_only$y, c(-3, -3))
)

# Replay the issue's transition model using the same random numbers.
for (beta in c(0.5, 1, 2)) {
  for (alpha in c(0, 0.6, 1e4)) {
    set.seed(421)
    walk <- ctrw_renewal_walk(.num_walks = 1, .n = 50, .alpha = alpha,
                              .beta = beta, .dx = 2, .dt = 0.3)
    set.seed(421)
    state <- 0L
    time <- 0
    position <- 0
    for (step in 2:50) {
      time <- time + stats::rexp(1, rate = 1 / (beta * (state + 1)^(beta - 1) * 0.3))
      position <- position + sample(c(-2, 2), 1)
      reset <- 1 - ((state + 1) / (state + 2))^alpha
      state <- if (stats::runif(1) < reset) 0L else state + 1L
      stopifnot(isTRUE(all.equal(walk$time_t[step], time)),
                walk$y[step] == position,
                walk$internal_state[step] == state)
    }
  }
}

invalid <- list(.num_walks = 0, .n = 1.5, .alpha = -1, .beta = 0,
                .dx = NA_real_, .dt = Inf, .initial_value = c(0, 1))
for (argument in names(invalid)) {
  result <- tryCatch(do.call(ctrw_renewal_walk, invalid[argument]), error = identity)
  stopifnot(inherits(result, "error"),
            grepl(argument, conditionMessage(result), fixed = TRUE))
}
