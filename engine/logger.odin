package engine

import k2log "../vendor/karl2d/log"

// logger_has_logger reports whether the context has a logger other than the default.
logger_has_logger :: k2log.has_logger

// logger_debug logs a debug message. Without a custom logger it prints to stdout.
logger_debug :: k2log.debug
// logger_debugf logs a formatted debug message. Without a custom logger it prints to stdout.
logger_debugf :: k2log.debugf

// logger_info logs an info message. Without a custom logger it prints to stdout.
logger_info :: k2log.info
// logger_infof logs a formatted info message. Without a custom logger it prints to stdout.
logger_infof :: k2log.infof

// logger_warn logs a warning. Without a custom logger it prints to stderr.
logger_warn :: k2log.warn
// logger_warnf logs a formatted warning. Without a custom logger it prints to stderr.
logger_warnf :: k2log.warnf

// logger_error logs an error. Without a custom logger it prints to stderr.
logger_error :: k2log.error
// logger_errorf logs a formatted error. Without a custom logger it prints to stderr.
logger_errorf :: k2log.errorf

// logger_fatal logs a fatal message. Without a custom logger it prints to stderr.
// It does not stop the program. Use logger_panic to stop it.
logger_fatal :: k2log.fatal
// logger_fatalf logs a formatted fatal message. Without a custom logger it prints to stderr.
// It does not stop the program. Use logger_panicf to stop it.
logger_fatalf :: k2log.fatalf

// logger_panic logs a panic message and aborts the program.
logger_panic :: k2log.panic
// logger_panicf logs a formatted panic message and aborts the program.
logger_panicf :: k2log.panicf

// logger_assert aborts when condition is false.
// The compiler removes the call when ODIN_DISABLE_ASSERT is set.
logger_assert :: k2log.assert
// logger_assertf aborts with a formatted message when condition is false.
// The compiler removes the call when ODIN_DISABLE_ASSERT is set.
logger_assertf :: k2log.assertf

// logger_ensure aborts when condition is false.
// Unlike logger_assert, it stays active when asserts are disabled.
logger_ensure :: k2log.ensure
// logger_ensuref aborts with a formatted message when condition is false.
// Unlike logger_assertf, it stays active when asserts are disabled.
logger_ensuref :: k2log.ensuref
