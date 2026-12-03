# initialize package env
OpenAIR_env <- new.env(parent = emptyenv())

# internal session state that is not a chatlog (e.g., warn-once flags)
OpenAIR_state <- new.env(parent = emptyenv())
