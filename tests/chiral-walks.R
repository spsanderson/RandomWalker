library(RandomWalker)

make_walk <- function(forward = 0, right = 0, left = 0, back = 0,
                      mix = 0, n = 5, step_length = 2) {
  random_chiral_walk(3, n, step_length, forward, right, left, back, mix,
                     .samp = FALSE, .dimensions = 2)
}

set.seed(311)
right <- make_walk(right = 1)
left <- make_walk(left = 1)
straight <- make_walk(forward = 1)
reverse <- make_walk(back = 1)
stopifnot(
  inherits(right, "tbl_df"),
  identical(names(right)[1:5], c("walk_number", "step_number", "x", "y",
                           "cum_sum_x")),
  is.factor(right$walk_number),
  identical(right$step_number, rep(1:5, 3)),
  identical(attr(right, "dimensions"), 2),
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
mixed <- random_chiral_walk(1, 20001, .samp = FALSE, .dimensions = 2)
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
fails(random_chiral_walk(.n = 0), ".n must be a positive integer")
fails(random_chiral_walk(.num_walks = 1.5), ".num_walks must be a positive integer")
fails(random_chiral_walk(.step_length = Inf), ".step_length must be a positive finite number")
fails(random_chiral_walk(.q_left = NA_real_), ".q_left must be a finite nonnegative number")
fails(random_chiral_walk(.q_mix = -1), ".q_mix must be a finite nonnegative number")
fails(make_walk(), "At least one turn weight must be positive")
missing_x <- left
missing_x$cum_sum_x <- NULL
stopifnot(identical(attr(missing_x, "dimensions"), 2))
fails(chiral_signed_area(missing_x), ".data must contain")
fails(chiral_signed_area(right[c(1, 1), ]), "steps must be unique")
right$cum_sum_x[1] <- Inf
fails(chiral_signed_area(right), "cum_sum_x must contain only finite numbers")


# Compare schema and metadata directly with the beta walk in each dimension.
for (dimensions in 1:3) {
  beta <- random_beta_walk(.num_walks = 2, .n = 10, .dimensions = dimensions)
  chiral <- random_chiral_walk(.num_walks = 2, .n = 10, .dimensions = dimensions)
  stopifnot(identical(names(beta), names(chiral)), nrow(chiral) == 16L)
}
default <- random_chiral_walk()
stopifnot(
  identical(attr(default, "samp"), TRUE),
  identical(attr(default, "replace"), TRUE),
  identical(attr(default, "sample_size"), 0.8),
  identical(attr(default, "samp_size"), 160L),
  identical(attr(default, "periods"), 160L),
  identical(attr(default, "dimensions"), 1),
  identical(default$step_number, rep(seq_len(160L), 3L))
)

for (replace in c(FALSE, TRUE)) {
  sampled <- random_chiral_walk(.num_walks = 2, .n = 10, .replace = replace,
                                .sample_size = 0.5, .dimensions = 2)
  stopifnot(
    identical(attr(sampled, "replace"), replace),
    identical(sampled$step_number, rep(1:5, 2)),
    all(abs(sampled$x) + abs(sampled$y) == (sampled$step_number != 1L))
  )
}
set.seed(314)
planar <- random_chiral_walk(.n = 8, .dimensions = 2)
set.seed(314)
projected <- random_chiral_walk(.n = 8)
set.seed(314)
embedded <- random_chiral_walk(.n = 8, .dimensions = 3)
stopifnot(
  identical(projected$y, planar$y),
  identical(embedded$x, planar$x),
  identical(embedded$y, planar$y),
  identical(chiral_signed_area(embedded), chiral_signed_area(planar)),
  all(embedded$z == 0),
  nrow(random_chiral_walk(.sample_size = 0)) == 0,
  all(random_chiral_walk(.n = 1, .replace = FALSE)$y == 0)
)
fails(chiral_signed_area(projected), ".data must have at least 2 dimensions")
first_walk <- planar[planar$walk_number == 1L, ]
stopifnot(
  identical(first_walk$cum_sum_x, cumsum(first_walk$x)),
  identical(first_walk$cum_min_x, cummin(first_walk$x)),
  identical(first_walk$cum_max_x, cummax(first_walk$x)),
  identical(first_walk$cum_mean_x, cmean(first_walk$x)),
  all(first_walk$cum_prod_x == 0)
)
summary <- summarize_walks(planar, cum_prod_x, walk_number)
stopifnot(nrow(summary) == 3L, all(summary$dimensions == 2),
          all(summary$fns == "random_chiral_walk"))
distance <- euclidean_distance(first_walk, cum_sum_x, cum_sum_y, TRUE)
stopifnot(is.na(distance[1]), all(distance[-1L] == 1))

fails(random_chiral_walk(.samp = NA), ".samp must be TRUE or FALSE")
fails(random_chiral_walk(.replace = 0), ".replace must be TRUE or FALSE")
fails(random_chiral_walk(.sample_size = 1.1), ".sample_size must be")
fails(random_chiral_walk(.dimensions = 4), ".dimensions must be")
