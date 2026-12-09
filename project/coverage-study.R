# Monte Carlo study of two-sided t intervals under rare stalls.
# Run from a clean R session; all samples and all settings use independent draws.

#' Simulate t intervals for one setting and retain the stall count and miss direction.
#' @param n Number of independent requests per sample.
#' @param p Probability of a stall (zero in the normal control).
#' @param f Fraction of population variance due to stalls.
#' @param reps Number of Monte Carlo samples.
#' @return Data frame of stall counts and indicators for intervals below or above zero.
simulate_intervals <- function(n, p, f, reps) {
  z <- matrix(rnorm(n * reps), nrow = n)
  if (f == 0) {
    x <- z
    k <- integer(reps)
  } else {
    b <- matrix(rbinom(n * reps, size = 1, prob = p), nrow = n)
    k <- colSums(b)
    x <- sqrt(1 - f) * z + sqrt(f / (p * (1 - p))) * (b - p)
  }
  center <- colMeans(x)
  s <- sqrt(colSums((x - rep(center, each = n))^2) / (n - 1))
  half <- qt(0.975, df = n - 1) * s / sqrt(n)
  data.frame(k = k, below = center + half < 0, above = center - half > 0)
}

#' Summarize coverage and allocate the coverage shortfall by observed stall count.
#' @param draws Output from simulate_intervals().
#' @param group Logical vector identifying the samples to summarize.
#' @return Frequency, conditional miss probabilities, and weighted excess misses.
summarize_group <- function(draws, group) {
  w <- mean(group)
  below <- mean(draws$below[group])
  above <- mean(draws$above[group])
  data.frame(weight = w, below = below, above = above,
             contribution = w * (below + above - 0.05))
}

set.seed(506)
reps <- 10000L
sizes <- c(20L, 50L, 100L, 200L)
design <- expand.grid(n = sizes, p = c(.01, .02, .05, .10), f = c(.25, .75))
design <- rbind(design, data.frame(n = sizes, p = 0, f = 0))
design$lambda <- round(design$n * design$p, 8)
results <- vector("list", nrow(design))
decomp <- list()

for (i in seq_len(nrow(design))) {
  d <- design[i, ]
  out <- simulate_intervals(d$n, d$p, d$f, reps)
  covered <- !(out$below | out$above)
  est <- mean(covered)
  results[[i]] <- data.frame(d, coverage = est, mcse = sqrt(est * (1 - est) / reps),
                             zero = mean(out$k == 0), expected_zero = (1 - d$p)^d$n)
  if (d$lambda == 1) {
    rows <- rbind(summarize_group(out, out$k == 0),
                  summarize_group(out, out$k > 0))
    rows <- cbind(d[rep(1, 2), ], group = c("None", "One or more"), rows)
    stopifnot(abs(sum(rows$contribution) - (.95 - est)) < 1e-12)
    decomp[[length(decomp) + 1L]] <- rows
  }
}
results <- do.call(rbind, results)
decomp <- do.call(rbind, decomp)
rownames(decomp) <- NULL
grid <- subset(results, f > 0)
controls <- subset(results, f == 0)

# Independent settings give additive Monte Carlo variances for a difference.
pairs <- merge(grid, grid, by = c("lambda", "f"), suffixes = c("_a", "_b"))
pairs <- subset(pairs, n_a < n_b)
pairs$difference <- pairs$coverage_b - pairs$coverage_a
pairs$mcse <- sqrt(pairs$mcse_a^2 + pairs$mcse_b^2)
pairs$lo <- pairs$difference - 1.96 * pairs$mcse
pairs$hi <- pairs$difference + 1.96 * pairs$mcse
pairs <- pairs[order(pairs$f, pairs$lambda, pairs$n_a, pairs$n_b),
               c("f", "lambda", "n_a", "n_b", "difference", "mcse", "lo", "hi")]
stopifnot(nrow(grid) == 32L, nrow(controls) == 4L, nrow(decomp) == 12L)
