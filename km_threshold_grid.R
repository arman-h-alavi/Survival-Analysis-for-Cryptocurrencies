# Kaplan-Meier failure-definition grid, computed from the raw daily files in volume_data/
# Failure = the coin's series ends inside an unbroken run of >= W days with daily volume < threshold.
# Event time = launch day + (W - 1) days from the start of that final run (the day the W-th low day is reached).
# Censoring time = last observed day of the coin's own series.
# Two ways of treating calendar days that have no row in the CoinGecko export:
#   "fill"  : a missing day counts as a low-volume day (primary; see the gap diagnostics output)
#   "break" : a missing day breaks the run (sensitivity)

library(survival)
library(ggplot2)

args     <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", args[grep("^--file=", args)])
base_dir <- if (length(file_arg) > 0) dirname(normalizePath(file_arg)) else getwd()

volume_dir <- file.path(base_dir, "volume_data")
setwd(base_dir)

thresholds <- c(500, 1000, 1500)
windows    <- c(90, 180)
files      <- list.files(volume_dir, pattern = "\\.csv$", full.names = TRUE)
cat("Volume files found:", length(files), "\n")

# length of the run of TRUE values at the very end of a logical vector
trailing_run <- function(low) {
  r <- rle(low)
  if (length(r$values) == 0 || !r$values[length(r$values)]) return(0L)
  r$lengths[length(r$lengths)]
}

per_coin <- lapply(files, function(f) {
  d <- read.csv(f, stringsAsFactors = FALSE)
  d$date <- as.Date(substr(d$snapped_at, 1, 10))
  d <- d[!is.na(d$date) & !is.na(d$total_volume), ]
  d <- d[!duplicated(d$date), ]
  d <- d[order(d$date), ]
  if (nrow(d) == 0) return(NULL)
  full <- seq(min(d$date), max(d$date), by = "day")
  v <- d$total_volume[match(full, d$date)]          # NA where the export has no row
  out <- data.frame(id = sub("\\.csv$", "", basename(f)),
                    first = min(full), last = max(full), n_days = length(full),
                    n_missing_days = sum(is.na(v)), stringsAsFactors = FALSE)
  for (thr in thresholds) {
    out[[paste0("fill_", thr)]]  <- trailing_run(is.na(v) | v < thr)
    out[[paste0("break_", thr)]] <- trailing_run(!is.na(v) & v < thr)
  }
  out
})
coins <- do.call(rbind, per_coin)
write.csv(coins, "km_grid_per_coin_runs.csv", row.names = FALSE)

times <- c(365, 730, 1095, 1825)
results <- list(); curves <- list()
for (mode in c("fill", "break")) for (thr in thresholds) for (W in windows) {
  run   <- coins[[paste0(mode, "_", thr)]]
  event <- as.integer(run >= W)
  run_start <- coins$last - run + 1                      # first day of the final low run (if any)
  end_date  <- ifelse(event == 1, run_start + (W - 1), coins$last)
  end_date  <- as.Date(end_date, origin = "1970-01-01")
  time      <- as.numeric(end_date - coins$first)
  keep      <- time > 0
  if (mode == "fill" && thr == 1000 && W == 90) {
    primary <- data.frame(id = coins$id[keep], launch = coins$first[keep], end_date = end_date[keep],
                          survival_time = time[keep], event = event[keep])
  }
  fit <- survfit(Surv(time[keep], event[keep]) ~ 1, conf.type = "log-log")
  tab <- summary(fit)$table
  s   <- summary(fit, times = times, extend = TRUE)
  row <- data.frame(gap_mode = mode, threshold = thr, window = W,
                    n = sum(keep), failed = sum(event[keep]), censored = sum(1 - event[keep]),
                    dropped_zero_time = sum(!keep),
                    median_days = unname(tab["median"]), median_lo = unname(tab["0.95LCL"]),
                    median_hi = unname(tab["0.95UCL"]))
  for (i in seq_along(times)) {
    row[[paste0("S", times[i])]]    <- s$surv[i]
    row[[paste0("S", times[i], "_lo")]] <- s$lower[i]
    row[[paste0("S", times[i], "_hi")]] <- s$upper[i]
  }
  results[[length(results) + 1]] <- row
  curves[[length(curves) + 1]] <- data.frame(gap_mode = mode, threshold = thr, window = W,
        label = sprintf("$%s / %d days", format(thr, big.mark = ","), W),
        time = c(0, fit$time), surv = c(1, fit$surv), lo = c(1, fit$lower), hi = c(1, fit$upper))
}
grid <- do.call(rbind, results)
write.csv(grid, "km_grid_results.csv", row.names = FALSE)
print(grid, digits = 4)

cv <- do.call(rbind, curves)
cv$label <- factor(cv$label, levels = unique(cv$label[order(cv$threshold, cv$window)]))
cv$hi[is.na(cv$hi)] <- 1; cv$lo[is.na(cv$lo)] <- cv$surv[is.na(cv$lo)]
p <- ggplot(subset(cv, gap_mode == "fill"), aes(time, surv)) +
  geom_ribbon(aes(ymin = lo, ymax = hi), alpha = 0.2) + geom_step() +
  facet_wrap(~label, ncol = 3) + coord_cartesian(ylim = c(0, 1)) +
  labs(x = "Time since first observation (days)", y = "Survival probability") + theme_minimal()
ggsave("km_grid_curves.png", p, width = 10, height = 6, bg = "white")

# primary case ($1,000 / 90 days / fill): dataset, descriptive table and histogram
write.csv(primary, "km_primary_survival_data.csv", row.names = FALSE)
desc <- do.call(rbind, lapply(split(primary, primary$event), function(g) data.frame(
  status = ifelse(g$event[1] == 1, "Failed", "Censored"), n = nrow(g),
  min = min(g$survival_time), q1 = quantile(g$survival_time, 0.25), median = median(g$survival_time),
  mean = mean(g$survival_time), q3 = quantile(g$survival_time, 0.75), max = max(g$survival_time),
  sd = sd(g$survival_time))))
write.csv(desc, "km_primary_descriptives.csv", row.names = FALSE)
print(desc, digits = 5)
h <- ggplot(primary, aes(survival_time, fill = factor(event, labels = c("Censored", "Failed")))) +
  geom_histogram(binwidth = 100, position = "identity", alpha = 0.6) +
  scale_fill_manual(values = c("grey60", "tomato")) +
  labs(x = "Observed time (days)", y = "Number of coins", fill = "Status") + theme_minimal() +
  theme(legend.position = "top")
ggsave("km_primary_histogram.png", h, width = 8, height = 5, bg = "white")

# headline curve: $1,000 / 90 days / fill, with 95% log-log confidence band
fit_head <- survfit(Surv(survival_time, event) ~ 1, data = primary, conf.type = "log-log")
head_df  <- data.frame(time = c(0, fit_head$time), surv = c(1, fit_head$surv),
                       lo   = c(1, fit_head$lower), hi  = c(1, fit_head$upper))
head_df$lo[is.na(head_df$lo)] <- head_df$surv[is.na(head_df$lo)]   # band collapses onto the curve where undefined
head_df$hi[is.na(head_df$hi)] <- 1
med_head <- unname(summary(fit_head)$table["median"])
p_head <- ggplot(head_df, aes(time, surv)) +
  geom_ribbon(aes(ymin = lo, ymax = hi), alpha = 0.2) +
  geom_step() +
  geom_hline(yintercept = 0.5, linetype = "dashed", colour = "grey40") +
  geom_vline(xintercept = med_head, linetype = "dotted", colour = "grey40") +
  coord_cartesian(ylim = c(0, 1)) +
  labs(x = "Time since first observation (days)", y = "Survival probability") +
  theme_minimal()
ggsave("km_headline_curve.png", p_head, width = 8, height = 5, bg = "white")

# data diagnostics for the Methods section
diag <- data.frame(
  coins = nrow(coins),
  coins_with_missing_days = sum(coins$n_missing_days > 0),
  total_missing_days = sum(coins$n_missing_days),
  series_ending_before_2025_05_01 = sum(coins$last < as.Date("2025-05-01")),
  single_day_series = sum(coins$n_days == 1))
write.csv(diag, "km_grid_data_diagnostics.csv", row.names = FALSE)
print(diag)
