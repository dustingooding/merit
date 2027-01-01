# The tests and the proof. The parent directory sets the variables for the Ada tools.
enable_language(C)
enable_language(CXX)
find_program(GNATPROVE_EXECUTABLE gnatprove HINTS ${ada_tools_hint} REQUIRED)

# The time limit stops a test that hangs. The proof has no time limit, because its time depends on the changes.
set(unit_test LABELS unit TIMEOUT 300)

add_custom_target(merit_tests ALL
  COMMAND ${build_ada} -P ${CMAKE_CURRENT_SOURCE_DIR}/merit_tests.gpr
  COMMENT "Building the tests"
  VERBATIM)
add_dependencies(merit_tests merit)

# Each test program in src/ is a test. If merit_tests.gpr does not build it, the test fails.
file(GLOB test_programs CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/src/test_*.adb)
foreach(test_program ${test_programs})
  cmake_path(GET test_program STEM program)
  string(REGEX REPLACE "^test_" "" unit ${program})
  add_test(NAME ${unit} COMMAND ${PROJECT_BINARY_DIR}/tests/${program})
  set_tests_properties(${unit} PROPERTIES ${unit_test})
endforeach()

add_executable(test_c_api_from_c c/test_c_api.c)
set_target_properties(test_c_api_from_c PROPERTIES C_STANDARD 11 C_EXTENSIONS OFF)
target_compile_options(test_c_api_from_c PRIVATE -Wall -Wextra -Wpedantic -Werror)
target_link_libraries(test_c_api_from_c PRIVATE merit::merit)
add_test(NAME c_api_from_c COMMAND test_c_api_from_c)
set_tests_properties(c_api_from_c PROPERTIES ${unit_test})

add_executable(test_cpp_api cpp/test_cpp_api.cpp)
set_target_properties(test_cpp_api PROPERTIES CXX_STANDARD 20 CXX_STANDARD_REQUIRED ON CXX_EXTENSIONS OFF)
target_compile_options(test_cpp_api PRIVATE -Wall -Wextra -Wpedantic -Wshadow -Wconversion -Werror)
target_link_libraries(test_cpp_api PRIVATE merit::merit)
add_test(NAME cpp_api COMMAND test_cpp_api)
set_tests_properties(cpp_api PROPERTIES ${unit_test})

add_test(NAME no_external_symbols
  COMMAND ${CMAKE_COMMAND} -DLIBRARY=${library_file} -DNM=${ada_tools_dir}/nm
          -P ${CMAKE_CURRENT_SOURCE_DIR}/check_no_external_symbols.cmake)
set_tests_properties(no_external_symbols PROPERTIES ${unit_test})

add_test(NAME proof
  COMMAND ${with_ada_tools} ${GNATPROVE_EXECUTABLE} -P ${PROJECT_SOURCE_DIR}/merit.gpr -j${jobs} ${project_options})
set_tests_properties(proof PROPERTIES LABELS proof)

# The library does not depend on this proof, so it has a label of its own.
add_test(NAME proof_theory
  COMMAND ${with_ada_tools} ${GNATPROVE_EXECUTABLE} -P ${PROJECT_SOURCE_DIR}/theory/theory.gpr -j${jobs}
          ${project_options})
set_tests_properties(proof_theory PROPERTIES LABELS theory)

# Cargo builds the crate in rust/ with the library of this build.
option(MERIT_RUST_TESTS "Build the tests of the Rust interface. They need Cargo." ON)
if(MERIT_RUST_TESTS)
  find_program(CARGO_EXECUTABLE cargo HINTS $ENV{HOME}/.cargo/bin)
  if(NOT CARGO_EXECUTABLE)
    message(FATAL_ERROR "The tests of the Rust interface need Cargo: install Rust or set MERIT_RUST_TESTS=OFF")
  endif()
  cmake_path(GET library_file PARENT_PATH library_dir)
  set(cargo_test
    ${CMAKE_COMMAND} -E env MERIT_LIB_DIR=${library_dir} CARGO_TARGET_DIR=${PROJECT_BINARY_DIR}/rust
    ${CARGO_EXECUTABLE} test --quiet --locked --manifest-path ${PROJECT_SOURCE_DIR}/rust/Cargo.toml)

  add_custom_target(rust_tests ALL
    COMMAND ${cargo_test} --no-run
    COMMENT "Building the tests of the Rust interface"
    VERBATIM)
  add_dependencies(rust_tests merit)
  add_test(NAME rust_api COMMAND ${cargo_test})
  set_tests_properties(rust_api PROPERTIES ${unit_test})
endif()

# The recorded problems are in an HDF5 file.
option(MERIT_RECORDED_TESTS "Build the tests with recorded problems. They need the HDF5 C library." ON)
if(MERIT_RECORDED_TESTS)
  # Debian and Ubuntu install HDF5 in a directory of its own.
  set(hdf5_suffixes ${CMAKE_HOST_SYSTEM_PROCESSOR}-linux-gnu/hdf5/serial)
  find_library(HDF5_LIBRARY hdf5 PATHS /usr/lib PATH_SUFFIXES ${hdf5_suffixes})
  find_library(HDF5_HL_LIBRARY hdf5_hl PATHS /usr/lib PATH_SUFFIXES ${hdf5_suffixes})
  if(NOT HDF5_LIBRARY OR NOT HDF5_HL_LIBRARY)
    message(FATAL_ERROR "The tests with recorded problems need HDF5: install libhdf5-dev or set MERIT_RECORDED_TESTS=OFF")
  endif()
  cmake_path(GET HDF5_LIBRARY PARENT_PATH hdf5_dir)

  add_custom_target(recorded_tests ALL
    COMMAND ${build_ada} -XMERIT_HDF5_DIR=${hdf5_dir}
            -P ${CMAKE_CURRENT_SOURCE_DIR}/recorded/recorded_tests.gpr
    COMMENT "Building the tests with recorded problems"
    VERBATIM)
  add_dependencies(recorded_tests merit_tests)

  foreach(test recorded recorded_solver)
    add_test(NAME ${test}
      COMMAND ${PROJECT_BINARY_DIR}/recorded_tests/test_${test}
              ${CMAKE_CURRENT_SOURCE_DIR}/recorded/data/recorded.h5)
    set_tests_properties(${test} PROPERTIES ${unit_test})
  endforeach()
endif()
