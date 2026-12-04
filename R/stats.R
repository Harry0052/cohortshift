# Inference for the marginal gaps. Pure functions on a comparison result.
#
# Assumptions, stated because they limit what the numbers mean:
#  * The study count is treated as a simple random sample of the study
#    denominator, so the Wilson interval ignores any survey design effect.
#  * The target share is treated as known. Its own sampling error is not
#    available from aggregate counts and is not included.
# The output describes composition. It is not a treatment effect.

.wilson_interval <- function(count, n, conf) {
  z <- stats::qnorm(1 - (1 - conf) / 2)
  p <- count / n
  centre <- (p + z^2 / (2 * n)) / (1 + z^2 / n)
  half <- z * sqrt(p * (1 - p) / n + z^2 / (4 * n^2)) / (1 + z^2 / n)
  c(low = max(0, centre - half), high = min(1, centre + half))
}

# Cohen's h for two proportions: 2 asin(sqrt(p1)) - 2 asin(sqrt(p2)).
cohens_h <- function(p1, p2) {
  2 * asin(sqrt(p1)) - 2 * asin(sqrt(p2))
}

marginal_inference <- function(result, conf = 0.95) {
  if (!isTRUE(result$ok)) {
    stop("marginal_inference needs a successful comparison result.", call. = FALSE)
  }
  rows <- Filter(function(row) identical(row$evidence, "identified"), result$marginals)
  out <- lapply(rows, function(row) {
    p_study <- row$study_count / row$study_denominator
    p_target <- row$target_count / row$target_denominator
    ci <- .wilson_interval(row$study_count, row$study_denominator, conf)
    test <- stats::binom.test(row$study_count, row$study_denominator, p = p_target)
    data.frame(
      variable = row$variable, stratum = row$stratum,
      study_share = p_study, target_share = p_target,
      gap_pp = 100 * (p_study - p_target),
      gap_pp_low = 100 * (ci[["low"]] - p_target),
      gap_pp_high = 100 * (ci[["high"]] - p_target),
      cohens_h = cohens_h(p_study, p_target),
      p_value = test$p.value,
      stringsAsFactors = FALSE
    )
  })
  if (!length(out)) {
    return(data.frame())
  }
  do.call(rbind, out)
}
