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

foreach(unit checker enclosures)
  add_test(NAME ${unit} COMMAND ${CMAKE_CURRENT_BINARY_DIR}/tests/test_${unit})
  set_tests_properties(${unit} PROPERTIES LABELS unit)
endforeach()

add_test(NAME no_external_symbols
  COMMAND ${CMAKE_COMMAND} -DLIBRARY=${CMAKE_CURRENT_BINARY_DIR}/lib/libmerit.a -DNM=${ada_tools_dir}/nm
          -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/check_no_external_symbols.cmake)
set_tests_properties(no_external_symbols PROPERTIES LABELS unit)

add_test(NAME proof
  COMMAND ${with_ada_tools} ${GNATPROVE_EXECUTABLE} -P ${CMAKE_CURRENT_SOURCE_DIR}/merit.gpr -j${jobs}
          ${project_options})
set_tests_properties(proof PROPERTIES LABELS proof)

# The recorded problems are in an HDF5 file.
option(MERIT_RECORDED_TESTS "Build the tests with recorded problems. They need the HDF5 C library." ON)
if(MERIT_RECORDED_TESTS)
  # Debian and Ubuntu install HDF5 in a directory of its own. CMake finds that directory only in projects with C code.
  set(hdf5_suffixes ${CMAKE_HOST_SYSTEM_PROCESSOR}-linux-gnu/hdf5/serial)
  find_library(HDF5_LIBRARY hdf5 PATHS /usr/lib PATH_SUFFIXES ${hdf5_suffixes})
  find_library(HDF5_HL_LIBRARY hdf5_hl PATHS /usr/lib PATH_SUFFIXES ${hdf5_suffixes})
  if(NOT HDF5_LIBRARY OR NOT HDF5_HL_LIBRARY)
    message(FATAL_ERROR "The tests with recorded problems need HDF5: install libhdf5-dev or set MERIT_RECORDED_TESTS=OFF")
  endif()
  cmake_path(GET HDF5_LIBRARY PARENT_PATH hdf5_dir)

  add_custom_target(recorded_tests ALL
    COMMAND ${build_ada} -XMERIT_HDF5_DIR=${hdf5_dir}
            -P ${CMAKE_CURRENT_SOURCE_DIR}/tests/recorded/recorded_tests.gpr
    COMMENT "Building the tests with recorded problems"
    VERBATIM)
  add_dependencies(recorded_tests merit_tests)

  add_test(NAME recorded
    COMMAND ${CMAKE_CURRENT_BINARY_DIR}/recorded_tests/test_recorded
            ${CMAKE_CURRENT_SOURCE_DIR}/tests/recorded/data/recorded.h5)
  set_tests_properties(recorded PROPERTIES LABELS unit)
endif()
