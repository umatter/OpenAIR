# Build R/sysdata.rda: the prompt templates of the high-level helpers.
#
# Run from the package root after editing a template:
#
#   Rscript data-raw/prompts.R
#
# and commit both this script and R/sysdata.rda. The templates are internal
# objects of the namespace (HELP-2): the helpers find them when called with
# `TheOpenAIR::` without the package being attached, and a user object with
# the same name cannot replace them. They are not exported and not package
# data; this script is their only source.
#
# The %s contract
# ---------------
# Each template is a plain data.frame with two character columns, `role`
# ("system", "user" or "assistant") and `content`, one row per message, in the
# order sent to the API. The helper's input is put into the LAST row with
#
#   sprintf(content[nrow], input_1, ..., input_n)
#
# (run_template() in R/run_template.R), so:
#
# * the last row is a "user" message and holds exactly one `%s` per input:
#   one for every template except extract_entities_prompt, which takes two
#   (the entity types, then the text);
# * the last row holds no other `%` (sprintf would read it as a conversion;
#   write `%%` for a literal percent sign);
# * earlier rows (system message, few-shot examples) are sent as they are and
#   may contain `%`, e.g. the `%>%` in nested_to_pipe_prompt.
#
# The input is always a sprintf argument, never part of the format, so a `%`
# in the user's code is harmless. Keep every template plain ASCII (an R CMD
# check NOTE otherwise, PKG-17). tests/testthat/test-prompts.R checks all of
# this.

if (!file.exists("DESCRIPTION") ||
    !any(grepl("^Package: TheOpenAIR$", readLines("DESCRIPTION")))) {
  stop("Run this script from the root of the TheOpenAIR package.")
}

template <- function(role, content) {
  data.frame(role = role, content = content, stringsAsFactors = FALSE)
}

# add_roxygen(): one function's source -> its roxygen2 block
add_roxygen_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You improve/add roxygen2 documentation to R functions.",
    paste0(
      "Please add a detailed roxygen2 documentation to the following R ",
      "function: \n %s. \n make sure to not add any notes/explanations to ",
      "your response. Simply return the roxygen2 documentation that is ",
      "placed above the function definition. Do not return the function ",
      "definition itself."
    )
  )
)

# extract_entities(): entity types, then the text -> CSV
extract_entities_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You extract entities of different types from a text.",
    paste0(
      "Please extract the following entities from the text below: %s.\n\n",
      "%s\n\n",
      "For each entity identified, indicate to which entity type it belongs ",
      "and add a short description of the entity.\n",
      "Return all of this information in a CSV-file format with the three ",
      "columns name, entity_type, and description.\n\n",
      "Thereby please place each CSV cell value in double quotes in order to ",
      "make sure that the CSV can be parsed properly. Thanks!"
    )
  )
)

# java_to_r(): Java code -> R code
java_to_r_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You are a helpful assistant.",
    paste0(
      "Here is a character string containing Java code: %s  Translate this ",
      "code into well-documented R code. Make sure that only the plain ",
      "(documented) code is returned, do not try to return this as a ",
      "markdown code block, and do not add any explanations."
    )
  )
)

# nested_to_pipe(): nested R code -> magrittr pipes (one few-shot turn)
nested_to_pipe_prompt <- template(
  role = c("system", "user", "assistant", "user"),
  content = c(
    "You assist in R programming tasks",
    paste0(
      "I have heard that there are two common ways of writing R code: one is ",
      "based on the magrittr package and uses the pipe operator and the ",
      "other is the traditional way of writing R code. How would you ",
      "summarize and call these two approaches more generally"
    ),
    paste0(
      "The two approaches to writing R code that you are referring to ",
      "are:\n1) Tidyverse-style programming: This style of programming is ",
      "based on the tidyverse set of packages, which includes the magrittr ",
      "package for using the pipe operator (%>%). The tidyverse emphasizes a ",
      "consistent and coherent approach to data manipulation and ",
      "visualization, with an emphasis on using \"tidy data\" principles. ",
      "Tidyverse-style programming often involves chaining together multiple ",
      "functions using the pipe operator, which can make the code more ",
      "readable and easier to understand.\n2) Base R-style programming: This ",
      "style of programming uses the traditional R syntax and functions that ",
      "are built into the base R package. This approach to programming is ",
      "often used by R users who have been using R for a longer period of ",
      "time and are more comfortable with the traditional R syntax.\nIt's ",
      "important to note that both styles of programming have their ",
      "advantages and disadvantages, and the choice of which style to use may ",
      "depend on the specific task at hand, personal preference, and the ",
      "preferences of the people you are collaborating with."
    ),
    paste0(
      "The following R code is written in traditional R-style ",
      "programming:\n%s\nRewrite this code in the tidyverse-style (based on ",
      "the pipe operator). Make sure to provide everything in one code block. ",
      "Do not provide any explanations, just provide this one code block. In ",
      "addition, assume that all necessary R packages are already loaded to ",
      "run the converted code. Do not add any library() statements in the ",
      "code block."
    )
  )
)

# python_to_r(): Python code -> R code
python_to_r_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You are a helpful assistant.",
    paste0(
      "Here is a character string containing Python code: %s  Translate ",
      "this code into well-documented R code. Make sure that only the plain ",
      "(documented) code is returned, do not try to return this as a ",
      "markdown code block, and do not add any explanations."
    )
  )
)

# r_to_python(): R code -> Python code
r_to_python_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You are a helpful assistant.",
    paste0(
      "Here is a character string containing R code: %s Translate this code ",
      "into well-documented Python code. Make sure that only the plain ",
      "(documented) code is returned, do not try to return this as a ",
      "markdown code block, and do not add any explanations."
    )
  )
)

# refactor(): R code -> refactored R code
refactor_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You are a helpful assistant, supporting programming tasks in R.",
    paste0(
      "the following R code could be further improved. Please refactor it. ",
      "Make sure that the functionality is not changed at all. Return ",
      "everything in one code block and do not return any explanations, only ",
      "return the code. %s"
    )
  )
)

# references_to_bibtex(): plain-text references -> BibTeX (one few-shot turn)
references_to_bibtex_prompt <- template(
  role = c("system", "user", "assistant", "user"),
  content = c(
    "You are a helpful assistant.",
    paste0(
      "Here is a list of literature references:\n Gentzkow, Matthew, and ",
      "Jesse M. Shapiro. 2010. \"What Drives Media Slant? Evidence From U.S. ",
      "Daily Newspapers.\" Econometrica 78 (1): 35-71. ",
      "https://doi.org/https://doi.org/10.3982/ECTA7195.\n",
      "Gentzkow, Matthew, Jesse M. Shapiro, and Matt Taddy. 2019. ",
      "\"Measuring Group Differences in High-Dimensional Choices: Method and ",
      "Application to Congressional Speech.\" Econometrica 87 (4): 1307-40. ",
      "https://doi.org/https://doi.org/10.3982/ECTA16566. \n",
      "Please convert it into bibtex entries. Importantly, only return the ",
      "bibtex entries without any additional text/explanation"
    ),
    paste0(
      "```\n",
      "@article{gentzkow2010drives,\n",
      "  title={What drives media slant? Evidence from US daily newspapers},\n",
      "  author={Gentzkow, Matthew and Shapiro, Jesse M},\n",
      "  journal={Econometrica},\n",
      "  volume={78},\n",
      "  number={1},\n",
      "  pages={35--71},\n",
      "  year={2010},\n",
      "  doi={https://doi.org/10.3982/ECTA7195}\n",
      "}\n",
      "\n",
      "@article{gentzkow2019measuring,\n",
      "  title={Measuring Group Differences in High-Dimensional Choices: ",
      "Method and Application to Congressional Speech},\n",
      "  author={Gentzkow, Matthew and Shapiro, Jesse M and Taddy, Matt},\n",
      "  journal={Econometrica},\n",
      "  volume={87},\n",
      "  number={4},\n",
      "  pages={1307--1340},\n",
      "  year={2019},\n",
      "  doi={https://doi.org/10.3982/ECTA16566}\n",
      "}\n",
      "```"
    ),
    paste0(
      "Here is another list of literature references to be converted to ",
      "bibtex entries:\n %s \n Make sure that only the plain text is ",
      "returned, do not try to return this as a markdown code block."
    )
  )
)

# write_test(): R function -> testthat tests
write_test_prompt <- template(
  role = c("system", "user"),
  content = c(
    "You are a helpful assistant.",
    paste0(
      "write a test for the following R function following the common test ",
      "procedure implemented in the testthat package: \n %s \n     \n make ",
      "sure to not add any notes/explanations to your response. Simply ",
      "return the documented R code that constitutes the test."
    )
  )
)

# version = 2 keeps the file readable by R < 3.5.0 (DESCRIPTION: R >= 2.10)
save(
  add_roxygen_prompt,
  extract_entities_prompt,
  java_to_r_prompt,
  nested_to_pipe_prompt,
  python_to_r_prompt,
  r_to_python_prompt,
  refactor_prompt,
  references_to_bibtex_prompt,
  write_test_prompt,
  file = file.path("R", "sysdata.rda"),
  compress = "bzip2",
  version = 2
)
