# Extra Kaplan-Meier checks for the headline definition ($1,000 / 90 days, missing days = low volume)
#   1. Robustness of the headline estimate to censoring, time-origin and early-ending-series choices
#   2. Life table: conditional probability of failure in successive intervals, six definitions
#   3. Kaplan-Meier curves by cohort of first observation (descriptive only)
# Runs from the raw daily files in volume_data/. Event time = first day of the final low-volume run + (W - 1) days.

library(survival)
library(ggplot2)

args     <- commandArgs(trailingOnly = FALSE)
file_arg <- sub("^--file=", "", args[grep("^--file=", args)])
base_dir <- if (length(file_arg) > 0) dirname(normalizePath(file_arg)) else getwd()

volume_dir <- file.path(base_dir, "volume_data")
setwd(base_dir)

thresholds  <- c(500, 1000, 1500)
common_cens <- as.Date("2025-06-03")
files       <- list.files(volume_dir, pattern = "\\.csv$", full.names = TRUE)
cat("Volume files found:", length(files), "\n")

# length of the run of TRUE values at the very end of a logical vector
trailing_run <- function(low) {
  r <- rle(low)
  if (length(r$values) == 0 || !r$values[length(r$values)]) return(0L)
  r$lengths[length(r$lengths)]
}

coins <- do.call(rbind, lapply(files, function(f) {
  d <- read.csv(f, stringsAsFactors = FALSE)
  d$date <- as.Date(substr(d$snapped_at, 1, 10))
  d <- d[!is.na(d$date) & !is.na(d$total_volume), ]
  d <- d[!duplicated(d$date), ]
  d <- d[order(d$date), ]
  if (nrow(d) == 0) return(NULL)
  full <- seq(min(d$date), max(d$date), by = "day")
  v    <- d$total_volume[match(full, d$date)]
  pos  <- which(!is.na(v) & v > 0)                      # days with positive reported volume
  out <- data.frame(id = sub("\\.csv$", "", basename(f)),
                    first = min(full), last = max(full),
                    first_pos = if (length(pos) > 0) full[pos[1]] else as.Date(NA),
                    stringsAsFactors = FALSE)
  for (thr in thresholds) {
    low <- is.na(v) | v < thr                           # fill: a missing day counts as low volume
    out[[paste0("run_", thr)]] <- trailing_run(low)
    out[[paste0("runpos_", thr)]] <- if (length(pos) > 0) trailing_run(low[pos[1]:length(low)]) else NA_integer_
  }
  out
}))
cat("Coins read:", nrow(coins), "\n")

times <- c(365, 1095, 1825)
km_row <- function(label, time, event) {
  keep <- time > 0
  fit  <- survfit(Surv(time[keep], event[keep]) ~ 1, conf.type = "log-log")
  tab  <- summary(fit)$table
  s    <- summary(fit, times = times, extend = TRUE)
  data.frame(check = label, n = sum(keep), failed = sum(event[keep]), censored = sum(1 - event[keep]),
             median_days = unname(tab["median"]), median_lo = unname(tab["0.95LCL"]), median_hi = unname(tab["0.95UCL"]),
             S365 = s$surv[1], S1095 = s$surv[2], S1825 = s$surv[3])
}

# ---- 1. robustness of the headline estimate ($1,000 / 90 days) ----
W <- 90; run <- coins$run_1000
event <- as.integer(run >= W)
ev_date <- coins$last - run + 1 + (W - 1)
asdate <- function(x) as.Date(x, origin = "1970-01-01")   # ifelse() drops the Date class
t_own    <- as.numeric(asdate(ifelse(event == 1, ev_date, coins$last)) - coins$first)
t_common <- as.numeric(asdate(ifelse(event == 1, ev_date, common_cens)) - coins$first)
rob <- list()
rob[[1]] <- km_row("Headline (censor at own last day)", t_own, event)
rob[[2]] <- km_row("Censor at 3 Jun 2025 for all", t_common, event)
early <- coins$last < as.Date("2025-05-01")
rob[[3]] <- km_row("Exclude series ending before 1 May 2025", t_own[!early], event[!early])
# time origin at the first day with positive volume (coins that never record volume are dropped)
ok <- !is.na(coins$first_pos)
rp <- coins$runpos_1000[ok]; ev_p <- as.integer(rp >= W)
evd_p <- coins$last[ok] - rp + 1 + (W - 1)
t_pos <- as.numeric(asdate(ifelse(ev_p == 1, evd_p, coins$last[ok])) - coins$first_pos[ok])
rob[[4]] <- km_row("Origin at first non-zero volume", t_pos, ev_p)
robust <- do.call(rbind, rob)
write.csv(robust, "km_robustness.csv", row.names = FALSE)
print(robust, digits = 4)
cat("Coins that never record positive volume:", sum(!ok), "\n")

# ---- 2. life table: conditional failure probability by interval, six definitions ----
edges <- c(0, 365, 730, 1095, 1825)
lt <- list()
for (thr in thresholds) for (Wd in c(90, 180)) {
  rn <- coins[[paste0("run_", thr)]]
  ev <- as.integer(rn >= Wd)
  tm <- as.numeric(asdate(ifelse(ev == 1, coins$last - rn + 1 + (Wd - 1), coins$last)) - coins$first)
  keep <- tm > 0
  fit <- survfit(Surv(tm[keep], ev[keep]) ~ 1)
  S <- summary(fit, times = edges, extend = TRUE)$surv
  for (i in 1:(length(edges) - 1)) {
    lt[[length(lt) + 1]] <- data.frame(threshold = thr, window = Wd, from = edges[i], to = edges[i + 1],
      at_risk_start = sum(tm[keep] >= edges[i]), cond_failure_prob = 1 - S[i + 1] / S[i])
  }
}
lifetable <- do.call(rbind, lt)
write.csv(lifetable, "km_lifetable.csv", row.names = FALSE)
print(subset(lifetable, threshold == 1000 & window == 90), digits = 4)

# ---- 3. cohort of first observation (descriptive; headline definition) ----
yr  <- as.integer(format(coins$first, "%Y"))
grp <- cut(yr, breaks = c(2012, 2021, 2023, 2025), labels = c("2013-2021", "2022-2023", "2024-2025"))
keep <- t_own > 0
cres <- list(); ccurves <- list()
for (g in levels(grp)) {
  k <- keep & grp == g
  fit <- survfit(Surv(t_own[k], event[k]) ~ 1, conf.type = "log-log")
  tt <- c(365, 730, 1095, 1825)
  s  <- summary(fit, times = tt, extend = TRUE)
  row <- data.frame(cohort = g, n = sum(k), failed = sum(event[k]))
  for (i in seq_along(tt)) {
    row[[paste0("atrisk", tt[i])]] <- s$n.risk[i]
    row[[paste0("S", tt[i])]]      <- ifelse(s$n.risk[i] >= 20, s$surv[i], NA)   # report only where >= 20 coins remain at risk
    row[[paste0("S", tt[i], "_lo")]] <- ifelse(s$n.risk[i] >= 20, s$lower[i], NA)
    row[[paste0("S", tt[i], "_hi")]] <- ifelse(s$n.risk[i] >= 20, s$upper[i], NA)
  }
  cres[[length(cres) + 1]] <- row
  ccurves[[length(ccurves) + 1]] <- data.frame(cohort = g, time = c(0, fit$time), surv = c(1, fit$surv),
                                               n_risk = c(sum(k), fit$n.risk))
}
cohort <- do.call(rbind, cres)
write.csv(cohort, "km_cohort_results.csv", row.names = FALSE)
print(cohort, digits = 3)
cv <- do.call(rbind, ccurves)
cv <- cv[cv$n_risk >= 20, ]                                 # draw each curve only while >= 20 coins remain at risk
p <- ggplot(cv, aes(time, surv, linetype = cohort)) + geom_step() +
  coord_cartesian(ylim = c(0, 1)) +
  scale_x_continuous(expand = expansion(mult = c(0.02, 0.06))) +   # keeps the last axis label inside the plot
  labs(x = "Time since first observation (days)", y = "Survival probability", linetype = "First observed") +
  theme_minimal() + theme(legend.position = "top")
ggsave("km_cohort_curves.png", p, width = 8, height = 5, bg = "white")
