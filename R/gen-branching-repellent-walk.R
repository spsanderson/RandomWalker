#' Generate a Self-Repellent Branching Random Walk
#'
#' @family Generator Functions
#' @family Continuous Distribution
#' @author Steven P. Sanderson II, MPH
#'
#' @description
#' Simulate independent populations of branching particles in one, two, or
#' three dimensions. Children take Gaussian steps from their parents and
#' favor positions away from children already placed in the same generation.
#'
#' @details
#' Each population starts with one particle at the origin at step 1
#' (generation zero). Each parent has two offspring slots. If the number
#' of slots exceeds `.max_particles`, the generator samples that many slots
#' uniformly without replacement before placing the children.
#'
#' For each child, draw `.n_candidates` points around its parent with
#' independent Gaussian increments on each axis. The first child takes the
#' first proposal. Each later child chooses a proposal with weight proportional
#' to `exp(-.penalty * k)`, where `k` counts previously placed children
#' in this generation at Euclidean distance strictly below `.repel_dist`.
#' One candidate, zero penalty, or zero radius disables repulsion.
#'
#' This sequential sampling scheme approximates the interaction in Bovier,
#' Hartung, and den Hollander (2026). The paper studies an uncapped,
#' one-dimensional process with a joint transition law. The same scaling
#' is provided for comparison in all dimensions.
#'
#' @param .num_walks Positive integer number of independent populations.
#'   Default is 1.
#' @param .n Nonnegative integer number of generations after the founder.
#'   Default is 7.
#' @param .sd Finite nonnegative standard deviation of each Gaussian increment.
#'   Default is 1.
#' @param .repel_dist Finite nonnegative interaction radius. Default is 0.5.
#' @param .penalty Finite nonnegative penalty per nearby child. Default is 1.5.
#' @param .n_candidates Positive integer number of proposals per child.
#'   Default is 5.
#' @param .max_particles Positive integer population cap per generation and
#'   walk. Default is 1024.
#' @param .initial_value Finite starting value for cumulative statistics only.
#'   Default is 0. The founder stays at the origin.
#' @param .dimensions Number of spatial dimensions (1, 2, or 3). Default is 1.
#' @param .n_gen Alternative name for the generation count. Defaults to `.n`.
#'   If both are supplied, they must agree.
#'
#' @return An ungrouped tibble with one row per particle. The factor
#'   `walk_number` identifies the population, `step_number` is the generation
#'   plus one, and `particle_number` gives placement order within that step.
#'   Particle numbers restart at each step and do not identify lineages.
#'
#'   The generated positions are in `y` (1D), `x` and `y` (2D), or `x`, `y`,
#'   and `z` (3D) according to `.dimensions`. Each corresponding `*_scaled`
#'   column multiplies the position at generation `g` by `2^(-g / 3)`.
#'
#'   Cumulative statistics follow row order within each population across
#'   generations. For example, `cum_sum_y`, `cum_min_y`, `cum_max_y`, and
#'   `cum_mean_y` add `.initial_value` to the running sum, minimum, maximum,
#'   and mean of the positions in `y`. The product `cum_prod_y` starts at
#'   `.initial_value` and multiplies by `1 + y` for each row.
#'
#' @references
#' Bovier, A., Hartung, L., & den Hollander, F. (2026).
#' *Markovian self-repellent branching random walk*.
#' arXiv:2612.39077. \url{https://arxiv.org/abs/2612.39077}
#'
#' @examples
#' set.seed(346)
#' population <- branching_repellent_walk(.n = 4, .max_particles = 10)
#' table(population$step_number)
#' population[population$step_number == 5, c("particle_number", "y", "y_scaled")]
#'
#' branching_repellent_walk(.num_walks = 2, .n_gen = 2, .dimensions = 2)
#' @name branching_repellent_walk
NULL

#' @rdname branching_repellent_walk
#' @export
branching_repellent_walk <- function(.num_walks = 1, .n = 7, .sd = 1,
                                      .repel_dist = 0.5, .penalty = 1.5,
                                      .n_candidates = 5L, .max_particles = 1024L,
                                      .initial_value = 0, .dimensions = 1,
                                      .n_gen = .n) {
  # Checks
  finite_scalar <- function(x) {
    is.numeric(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
  }
  counts <- list(.num_walks = .num_walks, .n = .n, .n_gen = .n_gen,
                 .n_candidates = .n_candidates, .max_particles = .max_particles)
  for (argument in names(counts)) {
    value <- counts[[argument]]
    minimum <- if (argument %in% c(".n", ".n_gen")) 0 else 1
    if (!finite_scalar(value) || value < minimum || value > .Machine$integer.max ||
        value != floor(value)) {
      rlang::abort(paste(argument, "must be an integer of at least", minimum))
    }
  }
  if (!missing(.n) && .n != .n_gen) {
    rlang::abort(".n and .n_gen must agree when both are supplied.")
  }
  params <- list(.sd = .sd, .repel_dist = .repel_dist, .penalty = .penalty)
  for (argument in names(params)) {
    value <- params[[argument]]
    if (!finite_scalar(value) || value < 0) {
      rlang::abort(paste(argument, "must be a finite nonnegative number."))
    }
  }
  if (!finite_scalar(.initial_value)) {
    rlang::abort(".initial_value must be a finite number.")
  }
  if (!finite_scalar(.dimensions) || !.dimensions %in% 1:3) {
    rlang::abort(".dimensions must be 1, 2, or 3.")
  }
  if (.n_candidates > .Machine$integer.max %/% .dimensions) {
    rlang::abort(".n_candidates is too large for .dimensions.")
  }
  # Sum the geometric and capped parts before allocating the history.
  full <- min(.n_gen, floor(log2(.max_particles)))
  rows <- 2^(full + 1) - 1 + (.n_gen - full) * as.numeric(.max_particles)
  if (rows * .num_walks > .Machine$integer.max) {
    rlang::abort("Reduce .n or .n_gen, .max_particles, or .num_walks to fit the output.")
  }

  # Convert inputs to appropriate types
  num_walks <- as.integer(.num_walks)
  num_steps <- as.integer(.n_gen)
  sd <- as.numeric(.sd)
  repel_dist <- as.numeric(.repel_dist)
  penalty <- as.numeric(.penalty)
  n_candidates <- as.integer(.n_candidates)
  dimensions <- as.integer(.dimensions)
  max_particles <- as.integer(.max_particles)
  initial_value <- as.numeric(.initial_value)

  # Define dimension names
  dim_names <- switch(.dimensions,
                      `1` = c("y"),
                      `2` = c("x", "y"),
                      `3` = c("x", "y", "z"))

  sizes <- as.integer(pmin(2^(0:num_steps), max_particles))
  steps <- rep(seq_along(sizes), sizes)
  particle_ids <- sequence(sizes)
  scale_factor <- 2^(-(steps - 1L) / 3)

  candidate_weights <- function(proposals, placed, previous) {
    if (repel_dist == 0 || penalty == 0) return(rep(1, n_candidates))

    # Compare normalized Euclidean distances to avoid squaring a large radius.
    distance_sq <- 0
    for (k in seq_len(dimensions)) {
      delta <- outer(proposals[k, ], placed[previous, k], "-")
      distance_sq <- distance_sq + (delta / repel_dist)^2
    }
    counts <- rowSums(distance_sq < 1)
    # Shift before exponentiation so the best weight is always one.
    exp(-penalty * (counts - min(counts)))
  }

  next_generation <- function(particles) {
    # Sample offspring slots, allowing at most two children per parent.
    n_off <- 2 * nrow(particles)
    slots <- if (n_off > max_particles) sample.int(n_off, max_particles) else seq_len(n_off)
    parents <- (slots - 1) %/% 2 + 1
    if (n_candidates == 1L) {
      noise <- stats::rnorm(length(parents) * dimensions, sd = sd)
      return(particles[parents, , drop = FALSE] +
               matrix(noise, ncol = dimensions, byrow = TRUE))
    }
    placed <- matrix(0, length(parents), dimensions)
    for (j in seq_along(parents)) {
      proposals <- matrix(stats::rnorm(n_candidates * dimensions, sd = sd),
                          nrow = dimensions) + particles[parents[j], ]
      pick <- 1L
      if (j > 1L) {
        weights <- candidate_weights(proposals, placed, seq_len(j - 1L))
        pick <- sample.int(n_candidates, 1L, prob = weights)
      }
      placed[j, ] <- proposals[, pick]
    }
    placed
  }

  # Generate a single population, including its founder at step one.
  single_branching_repellent_walk <- function(walk_id) {
    history <- vector("list", num_steps + 1L)
    history[[1L]] <- matrix(0, 1L, dimensions)
    for (g in seq_len(num_steps)) {
      history[[g + 1L]] <- next_generation(history[[g]])
    }
    positions <- do.call(rbind, history)
    colnames(positions) <- dim_names
    scaled <- positions * scale_factor
    colnames(scaled) <- paste0(dim_names, "_scaled")
    dplyr::tibble(
      walk_number = factor(walk_id),
      step_number = steps,
      particle_number = particle_ids,
      !!!as.data.frame(positions),
      !!!as.data.frame(scaled)
    )
  }

  walks <- purrr::map(seq_len(num_walks), single_branching_repellent_walk)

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

  metadata <- list(
    fns = "branching_repellent_walk", num_walks = num_walks,
    n = length(steps), periods = length(sizes), n_gen = num_steps,
    dimensions = dimensions, sd = sd, repel_dist = repel_dist, penalty = penalty,
    n_candidates = n_candidates, max_particles = max_particles,
    initial_value = initial_value
  )
  attributes(result) <- c(attributes(result), metadata)
  result
}
