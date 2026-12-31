cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "tinyasr_flutter")
project(${PROJECT_NAME} LANGUAGES C)

set(TINYASR_VERSION "0.2.0")
set(TINYASR_REPO "vahid75hj/tinyasr_flutter")

if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64|ARM64")
  set(TINYASR_ARCH "aarch64")
else()
  set(TINYASR_ARCH "x86_64")
endif()

set(TINYASR_ASSET "libtinyasr-linux-${TINYASR_ARCH}.so")
set(TINYASR_PREBUILT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/prebuilt/${TINYASR_ARCH}")
set(TINYASR_LIB_PATH "${TINYASR_PREBUILT_DIR}/libtinyasr.so")

file(MAKE_DIRECTORY "${TINYASR_PREBUILT_DIR}")

if(DEFINED ENV{TINYASR_NATIVE_DIR} AND NOT "$ENV{TINYASR_NATIVE_DIR}" STREQUAL "")
  set(_override_dir "$ENV{TINYASR_NATIVE_DIR}")
  set(_override_src "")
  foreach(_cand
      "${_override_dir}/linux-${TINYASR_ARCH}/libtinyasr.so"
      "${_override_dir}/${TINYASR_ARCH}/libtinyasr.so"
      "${_override_dir}/host/libtinyasr.so"
      "${_override_dir}/libtinyasr.so")
    if(EXISTS "${_cand}")
      set(_override_src "${_cand}")
      break()
    endif()
  endforeach()
  if("${_override_src}" STREQUAL "")
    message(FATAL_ERROR
      "TINYASR_NATIVE_DIR is set to '${_override_dir}' but libtinyasr.so was not found inside it.")
  endif()
  message(STATUS "tinyasr_flutter: using local native override ${_override_src}")
  configure_file("${_override_src}" "${TINYASR_LIB_PATH}" COPYONLY)
elseif(NOT EXISTS "${TINYASR_LIB_PATH}")
  set(_base_url "https://github.com/${TINYASR_REPO}/releases/download/v${TINYASR_VERSION}")
  set(_sums_file "${TINYASR_PREBUILT_DIR}/SHA256SUMS")
  set(_tmp_lib "${TINYASR_LIB_PATH}.download")

  message(STATUS "tinyasr_flutter: downloading ${_base_url}/SHA256SUMS")
  file(DOWNLOAD "${_base_url}/SHA256SUMS" "${_sums_file}"
    STATUS _sums_status
    TLS_VERIFY ON)
  list(GET _sums_status 0 _sums_code)
  if(NOT _sums_code EQUAL 0)
    file(REMOVE "${_sums_file}")
    message(FATAL_ERROR
      "Could not download TinyASR checksums from ${_base_url}/SHA256SUMS. "
      "Tag v${TINYASR_VERSION} so GitHub Actions publishes ${TINYASR_ASSET}, "
      "or set TINYASR_NATIVE_DIR to a local build (status: ${_sums_status}).")
  endif()

  file(STRINGS "${_sums_file}" _sums_lines)
  set(_expected_hash "")
  foreach(_line IN LISTS _sums_lines)
    if(_line MATCHES "^([0-9a-fA-F]+)[ \t]+[*]?${TINYASR_ASSET}$")
      string(TOLOWER "${CMAKE_MATCH_1}" _expected_hash)
      break()
    endif()
  endforeach()
  file(REMOVE "${_sums_file}")

  if("${_expected_hash}" STREQUAL "")
    message(FATAL_ERROR
      "SHA256SUMS for v${TINYASR_VERSION} does not contain an entry for ${TINYASR_ASSET}.")
  endif()

  message(STATUS "tinyasr_flutter: downloading ${_base_url}/${TINYASR_ASSET}")
  file(DOWNLOAD "${_base_url}/${TINYASR_ASSET}" "${_tmp_lib}"
    EXPECTED_HASH SHA256=${_expected_hash}
    STATUS _dl_status
    TLS_VERIFY ON)
  list(GET _dl_status 0 _dl_code)
  if(NOT _dl_code EQUAL 0)
    file(REMOVE "${_tmp_lib}")
    message(FATAL_ERROR
      "Failed to download or verify ${TINYASR_ASSET} (status: ${_dl_status}).")
  endif()
  file(RENAME "${_tmp_lib}" "${TINYASR_LIB_PATH}")
else()
  message(STATUS "tinyasr_flutter: using existing ${TINYASR_LIB_PATH}")
endif()

set(tinyasr_flutter_bundled_libraries
  "${TINYASR_LIB_PATH}"
  PARENT_SCOPE
)
