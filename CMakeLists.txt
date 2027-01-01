cmake_minimum_required(VERSION 3.25)
project(merit VERSION 0.1.0 LANGUAGES NONE)

# CMake calls the Ada tools. docs/development.md describes their installation.
set(ada_tools_hint $ENV{HOME}/.alire/bin)
find_program(GPRBUILD_EXECUTABLE gprbuild HINTS ${ada_tools_hint} REQUIRED)

# gprbuild finds the GNAT compiler on the PATH.
cmake_path(GET GPRBUILD_EXECUTABLE PARENT_PATH ada_tools_dir)
set(with_ada_tools ${CMAKE_COMMAND} -E env --modify PATH=path_list_prepend:${ada_tools_dir})
set(project_options -XMERIT_BUILD_DIR=${CMAKE_CURRENT_BINARY_DIR} -aP ${CMAKE_CURRENT_SOURCE_DIR}/gpr)
set(jobs 3)

# gprbuild finds the changed files, so these targets always call it. The option -s also builds again after a change of
# the compiler switches.
set(build_ada ${with_ada_tools} ${GPRBUILD_EXECUTABLE} -q -p -s -j${jobs} ${project_options})
set(library_file ${CMAKE_CURRENT_BINARY_DIR}/lib/libmerit.a)
add_custom_target(merit ALL
  COMMAND ${build_ada} -P ${CMAKE_CURRENT_SOURCE_DIR}/merit.gpr
  BYPRODUCTS ${library_file}
  COMMENT "Building libmerit.a"
  VERBATIM)

# The library for C and C++ programs.
add_library(merit::merit STATIC IMPORTED GLOBAL)
set_target_properties(merit::merit PROPERTIES
  IMPORTED_LOCATION ${library_file}
  INTERFACE_INCLUDE_DIRECTORIES ${CMAKE_CURRENT_SOURCE_DIR}/c_api/include)
add_dependencies(merit::merit merit)

# A project that uses merit with FetchContent gets the library only. Do not replace the option by include(CTest): it
# stops each test without a time limit after 25 minutes, and the proof can need more.
option(BUILD_TESTING "Build the tests and add the proof, if merit is the top-level project." ON)
if(PROJECT_IS_TOP_LEVEL AND BUILD_TESTING)
  enable_testing()
  add_subdirectory(tests)
endif()
