#include <string>

#include "flexbuffer_json.h"
#include "generic_factory.h"

text_style_check_reader::text_style_check_reader( const allow_object object_allowed )
    : object_allowed( object_allowed )
{
}

std::string text_style_check_reader::get_next( const JsonValue &jv ) const
{
    if( object_allowed == allow_object::yes && jv.test_object() ) {
        JsonObject jsobj = jv.get_object();
        return jsobj.get_string( "str" );
    }
    return jv.get_string();
}
