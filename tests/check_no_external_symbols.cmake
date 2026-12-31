# Fails if the library needs a symbol from outside, for example from the Ada run-time library.
# Inputs: NM (the nm tool), LIBRARY (the library archive).
execute_process(
  COMMAND ${NM} --undefined-only ${LIBRARY}
  OUTPUT_VARIABLE symbols
  RESULT_VARIABLE result)
if(NOT result EQUAL 0)
  message(FATAL_ERROR "nm failed on ${LIBRARY}")
endif()

string(REGEX MATCHALL " U [^\n]+" undefined "${symbols}")
list(FILTER undefined EXCLUDE REGEX "^ U merit_")
if(undefined)
  message(FATAL_ERROR "${LIBRARY} needs external symbols:${undefined}")
endif()
