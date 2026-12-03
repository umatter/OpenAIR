#' Extract blocks of a specified type from a list of blocks
#'
#' @param block_list A list of blocks, such as the output of
#'   [parse_response()].
#' @param block_type The type of blocks to be extracted, e.g. "code" or
#'   "text"; a character vector extracts blocks of any of the given types.
#'
#' @return A list of the blocks of the specified type, in their original
#'   order. Elements that are not lists or have no type are skipped.
#'
#' @author Jonathan Chassot
#'
#'
#' @examples
#' \dontrun{
#' # Example 1: Extract 'code' blocks
#' blocks <- list(
#'   list(type = "text", content = "Hello world!"),
#'   list(type = "code", content = "print('Hello world!')")
#' )
#' extract_blocks(blocks, "code")
#' # Output:
#' # [[1]]
#' # $type
#' # [1] "code"
#' #
#' # $content
#' # [1] "print('Hello world!')"
#'
#' # Example 2: Extract 'text' blocks
#' blocks <- list(
#'   list(type = "text", content = "Hello world!"),
#'   list(type = "code", content = "print('Hello world!')")
#' )
#' extract_blocks(blocks, "text")
#' # Output:
#' # [[1]]
#' # $type
#' # [1] "text"
#' #
#' # $content
#' # [1] "Hello world!"
#' }
#' @export
extract_blocks <- function(block_list, block_type) {
  # skip anything without a type instead of failing on it (TEXT-15)
  blocks <- Filter(function(x) {
    is.list(x) && isTRUE(any(x$type %in% block_type))
  }, block_list)
  unname(blocks)
}
