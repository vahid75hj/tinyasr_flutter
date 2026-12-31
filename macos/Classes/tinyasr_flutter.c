#include "tinyasr_flutter.h"

#include "../../src/tinyasr.h"
#include "../../src/tinylid.h"

// Touch the C API so -force_load / static linking keeps every exported symbol
// that Dart FFI looks up through DynamicLibrary.process().
__attribute__((used)) static void *tinyasr_flutter_keep[] = {
    (void *)tinyasr_version,
    (void *)tinyasr_load,
    (void *)tinyasr_load_file,
    (void *)tinyasr_set_para,
    (void *)tinyasr_set_para_file,
    (void *)tinyasr_free,
    (void *)tinyasr_chunk_ms,
    (void *)tinyasr_lang_count,
    (void *)tinyasr_lang,
    (void *)tinyasr_set_threads,
    (void *)tinyasr_session_new,
    (void *)tinyasr_session_push,
    (void *)tinyasr_session_finish,
    (void *)tinyasr_session_lang,
    (void *)tinyasr_session_set_context,
    (void *)tinyasr_session_free,
    (void *)tinyasr_file_new,
    (void *)tinyasr_file_set_context,
    (void *)tinyasr_file_push,
    (void *)tinyasr_file_finish,
    (void *)tinyasr_file_lang,
    (void *)tinyasr_file_next,
    (void *)tinyasr_file_progress,
    (void *)tinyasr_file_position,
    (void *)tinyasr_file_free,
    (void *)tinylid_load,
    (void *)tinylid_free,
    (void *)tinylid_detect,
    (void *)tinylid_set_vad,
};

uint32_t tinyasr_flutter_force_link(void) {
  (void)tinyasr_flutter_keep;
  return tinyasr_version();
}
