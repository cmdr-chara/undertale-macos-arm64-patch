using System;
using System.IO;
using UndertaleModLib.Compiler;

EnsureDataLoaded();
try {
    var g = new CodeImportGroup(Data);
    g.QueueReplace("gml_Object_obj_unfader_Create_0", "image_xscale = room_width * 2; image_yscale = room_height; action_move_to(0, 0); image_alpha = 0; tspeed = 0; over = 0; visible = false;");
    g.QueueReplace("gml_Object_obj_persistentfader_Create_0", "image_xscale = room_width; image_yscale = room_height; image_alpha = 0; tspeed = 0; over = 1; action_move_to(-20, -20); visible = false;");
    g.QueueReplace("gml_Object_obj_gameintro_fake_Step_0", "// skip disabled");
    g.QueueReplace("gml_Script_caster_free", "return 0;");
    g.QueueReplace("gml_Script_caster_get_pitch", "return 0;");
    g.QueueReplace("gml_Script_caster_get_volume", "return 0;");
    g.QueueReplace("gml_Script_caster_is_playing", "return 0;");
    g.QueueReplace("gml_Script_caster_load", "return 0;");
    g.QueueReplace("gml_Script_caster_loop", "return 0;");
    g.QueueReplace("gml_Script_caster_pause", "return 0;");
    g.QueueReplace("gml_Script_caster_play", "return 0;");
    g.QueueReplace("gml_Script_caster_play_l", "return 0;");
    g.QueueReplace("gml_Script_caster_resume", "return 0;");
    g.QueueReplace("gml_Script_caster_set_panning", "return 0;");
    g.QueueReplace("gml_Script_caster_set_pitch", "return 0;");
    g.QueueReplace("gml_Script_caster_set_volume", "return 0;");
    g.QueueReplace("gml_Script_caster_stop", "return 0;");
    g.QueueReplace("gml_Script_snd_isplaying", "return 0;");
    g.QueueReplace("gml_Script_snd_play", "return 0;");
    g.QueueReplace("gml_Script_snd_stop", "return 0;");
    g.Import();
    File.WriteAllText("/tmp/utmt/patchresult.txt", "v2 ok");
} catch (System.Exception e) {
    File.WriteAllText("/tmp/utmt/patchresult.txt", "err: " + e.Message);
}