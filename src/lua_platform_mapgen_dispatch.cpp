#if CATA_ENABLE_LUA_PLATFORM
#include "lua_platform_mapgen_dispatch.h"

#include <mutex>

#include "debug.h"
#include "lua_platform_runtime.h"
#include "thread_pool.h"

namespace cata::lua_platform
{

namespace
{

// Lua mapgen is main-thread-only.  Report the first off-thread attempt instead
// of silently generating without Mod mapgen.
void warn_offthread_mapgen()
{
    static std::once_flag warned;
    std::call_once( warned, [] {
        DebugLog( D_WARNING, D_MAP_GEN )
                << "Lua-first mapgen was skipped on a worker thread "
                << "(main-thread only)";
    } );
}

} // namespace

void dispatch_mapgen_postprocess( mapgendata &data )
{
    if( is_pool_worker_thread() ) {
        warn_offthread_mapgen();
        return;
    }
    dispatch_platform_mapgen_postprocess( data );
}

bool dispatch_mapgen_generate( mapgendata &data )
{
    if( is_pool_worker_thread() ) {
        warn_offthread_mapgen();
        return false;
    }
    return dispatch_platform_mapgen_generate( data );
}

} // namespace cata::lua_platform
#endif // CATA_ENABLE_LUA_PLATFORM
