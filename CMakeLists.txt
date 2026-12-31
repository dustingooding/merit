cmake_minimum_required(VERSION 3.25)
project(merit LANGUAGES NONE)

# CMake calls the Ada tools. docs/development.md describes their installation.
set(ada_tools_hint $ENV{HOME}/.alire/bin)
find_program(GPRBUILD_EXECUTABLE gprbuild HINTS ${ada_tools_hint} REQUIRED)
find_program(GNATPROVE_EXECUTABLE gnatprove HINTS ${ada_tools_hint} REQUIRED)

# gprbuild finds the GNAT compiler on the PATH.
cmake_path(GET GPRBUILD_EXECUTABLE PARENT_PATH ada_tools_dir)
set(with_ada_tools ${CMAKE_COMMAND} -E env --modify PATH=path_list_prepend:${ada_tools_dir})
set(project_options -XMERIT_BUILD_DIR=${CMAKE_CURRENT_BINARY_DIR} -aP ${CMAKE_CURRENT_SOURCE_DIR}/gpr)
set(jobs 3)

# gprbuild finds the changed files, so these targets always call it. The option -s also builds again after a change of
# the compiler switches.
set(build_ada ${with_ada_tools} ${GPRBUILD_EXECUTABLE} -q -p -s -j${jobs} ${project_options})
add_custom_target(merit ALL
  COMMAND ${build_ada} -P ${CMAKE_CURRENT_SOURCE_DIR}/merit.gpr
  COMMENT "Building libmerit.a"
  VERBATIM)
add_custom_target(merit_tests ALL
  COMMAND ${build_ada} -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/merit_tests.gpr
  COMMENT "Building the tests"
  VERBATIM)
add_dependencies(merit_tests merit)

enable_testing()

add_test(NAME enclosures COMMAND ${CMAKE_CURRENT_BINARY_DIR}/tests/test_enclosures)
set_tests_properties(enclosures PROPERTIES LABELS unit)

add_test(NAME no_external_symbols
  COMMAND ${CMAKE_COMMAND} -DLIBRARY=${CMAKE_CURRENT_BINARY_DIR}/lib/libmerit.a -DNM=${ada_tools_dir}/nm
          -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/check_no_external_symbols.cmake)
set_tests_properties(no_external_symbols PROPERTIES LABELS unit)

add_test(NAME proof
  COMMAND ${with_ada_tools} ${GNATPROVE_EXECUTABLE} -P ${CMAKE_CURRENT_SOURCE_DIR}/merit.gpr -j${jobs}
          ${project_options})
set_tests_properties(proof PROPERTIES LABELS proof)
