/* Script to override hud sprites for weapons with your custom ones
Usage:-
Call this code in MapInit block in your map script:

" REPLACE_WEAPON_SPRITES::SetReplacements( "path/to/sprites", "hudsprite01;sub/hudsprite02", "subfolder/weapon_balls;other/weapon_pants;weapon_..." ); "
-First parameter: base folder, relative to "sprites/" - you can put "" if you're not using it
-Second parameter: semicolon seperated list of the .spr files, each relative to the base folder (subfolders allowed, e.g. "borg/dktag640hud1")
-Final parameter: semicolon seperated list of the weapon .txt files, each relative to the base folder (subfolders allowed, e.g. "borg/weapon_crowbar").
 The weapon classname is taken from the last part of the entry, so "borg/weapon_crowbar" replaces weapon_crowbar using sprites/<base>/borg/weapon_crowbar.txt

Example:
REPLACE_WEAPON_SPRITES::SetReplacements( "scmod/bg/wpn", "borg/dktag640hud1;demon/dktag640hud4;special/phaser640hud2;phaser640hud5", "borg/weapon_crowbar;demon/weapon_gauss" );

NOTE: the sprite paths written INSIDE the weapon .txt files are not touched by this script, they must point to the right .spr yourself.
You can call SetReplacements as many times as you like in MapInit, one call per weapon or group of weapons. Each call ADDS to the previous ones.
If the same weapon classname is set in more than one call, the latest call wins.

If for some reason you want to disable sprites being replaced for certain maps, use this cvar followed by a semicolon seperated
list of weapons you want ignored:

"as_command rws_ignore_weapons weapon_balls;weapon_pants;weapon_..."

- Outerbeast

I have modified the script so it can take different folder paths for the .txt files as well, and the function can be called many times and it will add up instead of override the last list, which was much needed for multimap multireplacement mix/matching different weapon replacements in the main script - Garompa

CHANGES from the original version (each one is also marked with [CHANGE] where it happens in the code):
1. The weapon .txt entries can now contain subfolders (e.g. "borg/weapon_crowbar"), before they could only be located directly in the base folder.
   The classname is now taken from the last part of the entry, and the full path is stored per weapon.
2. SetReplacements can be called multiple times. Before, every call overwrote the weapon list (and the shared folder path), so only the last call worked.
3. The hooks are only registered once, no matter how many times SetReplacements is called. Before they were registered on every call.
4. Empty entries in the lists (e.g. from a trailing ";") are skipped instead of being precached/registered.
*/
CCVar cvarIgnoreWeaponSprReplacement( "rws_ignore_weapons", "", "Prevent this weapon from getting custom sprites in this map", ConCommandFlag::AdminOnly );

namespace REPLACE_WEAPON_SPRITES
{

// [CHANGE] The global "string strDirPath" was removed. A single shared folder was the reason every weapon had to be in the same folder,
// and it got overwritten by each call. The folder is now a local variable in SetReplacements and gets baked into each weapon's own path below.
array<string> STR_WEAPONS;      // [CHANGE] Weapon classnames only, e.g. "weapon_crowbar". Used for lookups, same purpose as before.
array<string> STR_WEAPON_PATHS; // [CHANGE] NEW: path of each weapon's .txt relative to "sprites/", without extension, e.g. "scmod/bg/wpn/borg/weapon_crowbar". Same index as STR_WEAPONS.
bool blHooksRegistered = false; // [CHANGE] NEW: makes sure the hooks are registered only once, since SetReplacements can now be called many times.

void SetReplacements(string strRootIn = "", string strHudSprs = "", string strWeapons = "")
{
    if( strHudSprs == "" || strWeapons == "" )
        return;

    // [CHANGE] strDirPath is now local (it used to be the global above) so one call can't affect the folders used by another call.
    const string strDirPath = strRootIn == "" ? "" : strRootIn + "/";
    // [CHANGE] The weapon list is now split into a local array of entries (can include subfolders) instead of directly overwriting the global STR_WEAPONS.
    const array<string> STR_HUD_SPRS = strHudSprs.Split( ";" );
    const array<string> STR_WPN_ENTRIES = strWeapons.Split( ";" );

    if( STR_HUD_SPRS.length() < 1 || STR_WPN_ENTRIES.length() < 1 )
        return;

    // [CHANGE] The old code reset the weapon lists here on every call (by assigning STR_WEAPONS). That is intentionally gone,
    // the lists now keep what earlier calls added, so many calls can be combined in MapInit.

    for( uint i = 0; i < STR_HUD_SPRS.length(); i++ )
    {
        // [CHANGE] Skip empty entries, e.g. caused by a trailing ";" in the list, so we don't precache a nonexistent file.
        if( STR_HUD_SPRS[i] == "" )
            continue;

        // Sprites can be in subfolders of the base folder, e.g. "borg/dktag640hud1" (the "/" is just part of the string)
        g_Game.PrecacheModel( "sprites/" + strDirPath + STR_HUD_SPRS[i] + ".spr" );
        g_Game.PrecacheGeneric( "sprites/" + strDirPath + STR_HUD_SPRS[i] + ".spr" );
    }

    for( uint j = 0; j < STR_WPN_ENTRIES.length(); j++ )
    {
        // [CHANGE] Skip empty entries (same reason as above)
        if( STR_WPN_ENTRIES[j] == "" )
            continue;

        // [CHANGE] The entry can now contain subfolders, e.g. "borg/weapon_crowbar". The weapon classname is the last segment ("weapon_crowbar"),
        // since that is the name the game knows the weapon by and the name the .txt file must have.
        const array<string> STR_PARTS = STR_WPN_ENTRIES[j].Split( "/" );
        const string strClassname = STR_PARTS[STR_PARTS.length() - 1];

        if( strClassname == "" )
            continue;

        // [CHANGE] Full path of this weapon's .txt relative to "sprites/", saved together with the classname so each weapon remembers its own folder.
        const string strFullPath = strDirPath + STR_WPN_ENTRIES[j];
        const int iExisting = STR_WEAPONS.find( strClassname );

        if( iExisting >= 0 )
            STR_WEAPON_PATHS[iExisting] = strFullPath; // [CHANGE] Same weapon was already set by an earlier call: replace its path, latest call wins
        else
        {
            // [CHANGE] New weapon: append the classname and its path to the lists (same index in both)
            STR_WEAPONS.insertLast( strClassname );
            STR_WEAPON_PATHS.insertLast( strFullPath );
        }

        g_Game.PrecacheGeneric( "sprites/" + strFullPath + ".txt" );
    }

    // [CHANGE] Hooks were registered on every call before, which would register them multiple times now that the function can be called repeatedly
    if( blHooksRegistered )
        return;

    g_Hooks.RegisterHook( Hooks::Player::PlayerSpawn, PlayerJoined );
    g_Hooks.RegisterHook( Hooks::Player::ClientPutInServer, PlayerJoined );
    g_Hooks.RegisterHook( Hooks::PickupObject::Collected, ItemCollected );
    blHooksRegistered = true;
}

void ChangeWpnHudSpr(EHandle hPlayer, EHandle hWeapon)
{
    if( !hPlayer || !hWeapon )
        return;

    CBasePlayerWeapon@ pWeapon = cast<CBasePlayerWeapon@>( hWeapon.GetEntity() );

    if( pWeapon is null )
        return;

    // [CHANGE] We need the index (not just whether it exists) to get the matching path from STR_WEAPON_PATHS
    const int iIndex = STR_WEAPONS.find( pWeapon.GetClassname() );

    if( iIndex >= 0 )
    {
        if( cvarIgnoreWeaponSprReplacement.GetString() != "" && 
            cvarIgnoreWeaponSprReplacement.GetString().Split( ";" ).find( pWeapon.GetClassname() ) >= 0 )
                return;

        // [CHANGE] Load this weapon's own stored path, instead of the old shared "strDirPath + classname"
        pWeapon.LoadSprites( cast<CBasePlayer@>( hPlayer.GetEntity() ), STR_WEAPON_PATHS[iIndex] );
    }
}

// Unchanged from the original
HookReturnCode PlayerJoined(CBasePlayer@ pPlayer)
{
    if( pPlayer is null )
        return HOOK_CONTINUE;
    // !-BUG-!: HasNamedPlayerItem handle is not valid when the player spawns (assuming), must get it a millisecond later
    for( uint i = 0; i < STR_WEAPONS.length(); i++ )
        g_Scheduler.SetTimeout( "ChangeWpnHudSpr", 0.5f, EHandle( pPlayer ), EHandle( pPlayer.HasNamedPlayerItem( STR_WEAPONS[i] ) ) );

    return HOOK_CONTINUE;
}

// Unchanged from the original
HookReturnCode ItemCollected(CBaseEntity@ pPickup, CBaseEntity@ pOther)
{
    if( pPickup is null || pOther is null || !pOther.IsPlayer() || cast<CBasePlayerWeapon@>( pPickup ) is null )
        return HOOK_CONTINUE;

    ChangeWpnHudSpr( pOther, pPickup );

    return HOOK_CONTINUE;
}

}
/* Special thanks to:
KernCore for scripting support */