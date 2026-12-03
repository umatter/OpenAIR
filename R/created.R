#' Extract Created DateTime from OpenAI API response 
#'
#' This function extracts the date-time string of when the response was created
#' from the parsed HTTP response of an API call to the
#' OpenAI chat completions endpoint.
#'
#' @param response a list object representing the HTTP response
#' @return a Date object representing the date-time string of when the response
#' was created
#'
#' @author Ulrich Matter umatter@protonmail.com
#' @export
#'
created <- function(response) {
  # Check if the response is a list
  if (!is.list(response)) {
    stop("Invalid response format. Expected list object.")
  }

  # Extract the created date-time integer from the response
  datetime <- response$created
  # Check if the ID is a character integer
  if (!is.integer(datetime)) {
    stop("Invalid response format. created must be an integer.")
  }
  # Seconds since the epoch as a UTC date-time, in base R (PKG-1)
  datetime <- as.POSIXct(datetime, origin = "1970-01-01", tz = "UTC")

  # Return the ID
  return(datetime)
}
