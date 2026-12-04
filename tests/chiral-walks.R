library(RandomWalker)

make_walk <- function(forward = 0, right = 0, left = 0, back = 0,
                      mix = 0, n = 5, step_length = 2) {
  chiral_random_walk(3, n, step_length, forward, right, left, back, mix)
}

set.seed(311)
right <- make_walk(right = 1)
left <- make_walk(left = 1)
straight <- make_walk(forward = 1)
reverse <- make_walk(back = 1)
stopifnot(
  inherits(right, "tbl_df"),
  identical(names(right), c("walk_number", "step_number", "x", "y",
                           "cum_sum_x", "cum_sum_y")),
  is.factor(right$walk_number),
  identical(right$step_number, rep(1:5, 3)),
  identical(attr(right, "dimensions"), 2L),
  all(right$x[right$step_number == 1] == 0),
  all(right$y[right$step_number == 1] == 0),
  all(chiral_signed_area(right)$signed_area == -4),
  all(chiral_signed_area(left)$signed_area == 4),
  all(chiral_signed_area(straight)$signed_area == 0),
  all(chiral_signed_area(reverse)$signed_area == 0),
  all(abs(straight$cum_sum_x) + abs(straight$cum_sum_y) ==
        (straight$step_number - 1) * 2),
  all(abs(reverse$cum_sum_x) + abs(reverse$cum_sum_y) ==
        (reverse$step_number %% 2 == 0) * 2),
  all(chiral_signed_area(make_walk(right = 1, n = 1))$signed_area == 0),
  all(chiral_signed_area(make_walk(right = 1, n = 2))$signed_area == 0),
  nrow(chiral_signed_area(right[0, ])) == 0
)

# Shuffling and translating the walks preserves the signed area.
shuffled <- left[sample.int(nrow(left)), ]
shuffled$cum_sum_x <- shuffled$cum_sum_x + 100
shuffled$cum_sum_y <- shuffled$cum_sum_y - 100
stopifnot(identical(chiral_signed_area(left), chiral_signed_area(shuffled)))
stopifnot(all(chiral_signed_area(left[left$step_number <= 3, ])$signed_area == 2))

# Check the weighted turn distribution by measuring consecutive moves.
set.seed(312)
mixed <- chiral_random_walk(1, 20001)
x <- mixed$x[-1L]
y <- mixed$y[-1L]
dot <- head(x, -1L) * tail(x, -1L) + head(y, -1L) * tail(y, -1L)
cross <- head(x, -1L) * tail(y, -1L) - head(y, -1L) * tail(x, -1L)
observed <- c(mean(dot == 1), mean(cross == -1),
              mean(dot == -1), mean(cross == 1))
stopifnot(
  all(abs(x) + abs(y) == 1),
  identical(mixed$cum_sum_x, cumsum(mixed$x)),
  identical(mixed$cum_sum_y, cumsum(mixed$y)),
  all(abs(observed - c(0.35, 0.45, 0.10, 0.10)) < 0.02)
)
set.seed(313)
uniform <- make_walk(mix = 1, n = 1000)
set.seed(313)
stopifnot(identical(uniform, make_walk(mix = 1, n = 1000)))
stopifnot(inherits(visualize_walks(right, .pluck = "cum_sum_x"), "ggplot"))

fails <- function(expr, message) {
  result <- tryCatch(force(expr), error = conditionMessage)
  stopifnot(is.character(result), grepl(message, result, fixed = TRUE))
}
fails(chiral_random_walk(.n = 0), ".n must be a positive integer")
fails(chiral_random_walk(.num_walks = 1.5), ".num_walks must be a positive integer")
fails(chiral_random_walk(.step_length = Inf), ".step_length must be a positive finite number")
fails(chiral_random_walk(.q_left = NA_real_), ".q_left must be a finite nonnegative number")
fails(chiral_random_walk(.q_mix = -1), ".q_mix must be a finite nonnegative number")
fails(make_walk(), "At least one turn weight must be positive")
fails(chiral_signed_area(data.frame()), ".data must contain")
fails(chiral_signed_area(right[c(1, 1), ]), "steps must be unique")
right$cum_sum_x[1] <- Inf
fails(chiral_signed_area(right), "cum_sum_x must contain only finite numbers")
