#' Check whether x is one finite real number.
#' @param x Candidate input.
#' @return One logical value.
finiteScalar <- function(x) {
  is.numeric(x) && is.null(dim(x)) && length(x) == 1L && is.finite(x)
}

#' Two-sided normal critical value.
#' @param level Scalar confidence level strictly between zero and one.
#' @return Positive normal quantile.
waldZ <- function(level) {
  if (!finiteScalar(level) || level <= 0 || level >= 1) {
    stop("The confidence level must be strictly between 0 and 1.")
  }
  if (level < 1e-8) {
    return(sqrt(pi / 2) * level)  # Avoid rounding the tail probability to 0.5.
  }
  qnorm((1 - level) / 2, lower.tail = FALSE)
}

#' Closed two-sided Wald interval.
#' @slot lower,upper Finite lower and upper endpoints.
#' @slot conf Confidence level strictly between zero and one.
setClass("waldCI", slots = c(lower = "numeric", upper = "numeric", conf = "numeric"),
         prototype = list(lower = 0, upper = 0, conf = 0.95))

#' Validate Wald interval slots.
#' @param object A waldCI object.
#' @return TRUE or a description of the invalid value.
setValidity("waldCI", function(object) {
  if (!finiteScalar(object@conf) || object@conf <= 0 || object@conf >= 1) {
    return("The confidence level must be strictly between 0 and 1.")
  }
  if (!finiteScalar(object@lower) || !finiteScalar(object@upper)) {
    return("Both endpoints must be finite numeric scalars.")
  }
  if (object@lower > object@upper) {
    return("The lower bound exceeds the upper bound.")
  }
  TRUE
})

#' Construct a Wald interval from one complete input pair.
#' @param level Confidence level strictly between zero and one.
#' @param mean,sterr Center and nonnegative standard error.
#' @param lb,ub Lower and upper bounds.
#' @return A validated waldCI object.
makeWaldCI <- function(level, mean = NULL, sterr = NULL, lb = NULL, ub = NULL) {
  z <- waldZ(level)
  if (is.null(lb) && is.null(ub)) {
    if (!finiteScalar(mean) || !finiteScalar(sterr) || sterr < 0) {
      stop("Supply a finite mean and a finite, nonnegative standard error.")
    }
    lb <- mean - z * sterr
    ub <- mean + z * sterr
  } else if (!is.null(mean) || !is.null(sterr) || is.null(lb) || is.null(ub)) {
    stop("Supply exactly one complete pair: mean and sterr, or lb and ub.")
  }
  new("waldCI", lower = lb, upper = ub, conf = level)
}

#' Read a Wald interval's bounds, mean, standard error, or level.
#' @param x A waldCI object.
#' @return One numeric value.
setGeneric("lb", function(x) standardGeneric("lb"))
setGeneric("ub", function(x) standardGeneric("ub"))
setGeneric("sterr", function(x) standardGeneric("sterr"))
setGeneric("level", function(x) standardGeneric("level"))
setMethod("lb", "waldCI", function(x) x@lower)
setMethod("ub", "waldCI", function(x) x@upper)
setMethod("level", "waldCI", function(x) x@conf)
setMethod("mean", "waldCI", function(x, ...) lb(x) / 2 + ub(x) / 2)
setMethod("sterr", "waldCI", function(x) {
  (ub(x) / 2 - lb(x) / 2) / waldZ(level(x))
})

#' Display the level and the two endpoints.
#' @param object A waldCI object.
#' @return The object, invisibly.
setMethod("show", "waldCI", function(object) {
  cat(sprintf("%g%% Wald CI: [%g, %g]\n", 100 * level(object), lb(object), ub(object)))
  invisible(object)
})

#' Extract both endpoints in increasing order.
#' @param x A waldCI object.
#' @param ... Unused.
#' @return A numeric vector of length two.
setMethod("as.numeric", "waldCI", function(x, ...) c(lb(x), ub(x)))

#' Copy validated bounds and level while preserving any subclass slots.
#' @param x Original Wald interval.
#' @param updated Validated interval containing the replacement values.
#' @return The updated object with its original class.
updateWald <- function(x, updated) {
  x@lower <- lb(updated)
  x@upper <- ub(updated)
  x@conf <- level(updated)
  validObject(x)
  x
}

#' Replace one Wald interval quantity.
#' @param x A waldCI object.
#' @param value Replacement scalar.
#' @return A validated waldCI object.
setGeneric("lb<-", function(x, value) standardGeneric("lb<-"))
setGeneric("ub<-", function(x, value) standardGeneric("ub<-"))
setGeneric("mean<-", function(x, value) standardGeneric("mean<-"))
setGeneric("sterr<-", function(x, value) standardGeneric("sterr<-"))
setGeneric("level<-", function(x, value) standardGeneric("level<-"))

setReplaceMethod("lb", "waldCI", function(x, value) {
  updateWald(x, makeWaldCI(level(x), lb = value, ub = ub(x)))
})
setReplaceMethod("ub", "waldCI", function(x, value) {
  updateWald(x, makeWaldCI(level(x), lb = lb(x), ub = value))
})
setReplaceMethod("mean", "waldCI", function(x, value) {
  updateWald(x, makeWaldCI(level(x), mean = value, sterr = sterr(x)))
})
setReplaceMethod("sterr", "waldCI", function(x, value) {
  updateWald(x, makeWaldCI(level(x), mean = mean(x), sterr = value))
})
setReplaceMethod("level", "waldCI", function(x, value) {
  updateWald(x, makeWaldCI(value, mean = mean(x), sterr = sterr(x)))
})

#' Test membership in a closed interval.
#' @param x A waldCI object.
#' @param value Numeric values to check.
#' @return One logical value per input value.
setGeneric("contains", function(x, value) standardGeneric("contains"))
setMethod("contains", c("waldCI", "numeric"), function(x, value) {
  lb(x) <= value & value <= ub(x)
})

#' Test whether two closed intervals intersect.
#' @param x,y Two waldCI objects.
#' @return One logical value.
setGeneric("overlap", function(x, y) standardGeneric("overlap"))
setMethod("overlap", c("waldCI", "waldCI"), function(x, y) {
  lb(x) <= ub(y) && lb(y) <= ub(x)
})

#' Transform the endpoints of an interval, retaining its confidence level.
#' @param x A waldCI object.
#' @param f A real-valued function monotone over the interval.
#' @return A waldCI object on the transformed scale.
setGeneric("transformCI", function(x, f) standardGeneric("transformCI"))
setMethod("transformCI", c("waldCI", "function"), function(x, f) {
  warning("The transformation must be monotone over the entire interval.",
          call. = FALSE)
  a <- f(lb(x))
  b <- f(ub(x))
  if (!finiteScalar(a) || !finiteScalar(b)) {
    stop("Each transformed endpoint must be one finite number.")
  }
  makeWaldCI(level(x), lb = min(a, b), ub = max(a, b))
})
