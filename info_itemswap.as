/* 

	info_itemswap - Custom entity that automatically swaps weapons and ammo in the player's loadout and placed in the world.
    by Outerbeast

	IMPORTANT: 
	- Write each old item in one line only or it might cause duplicated weapons
	- use one method only, using them simultaneously will cause issues and duplicated weapons
	
	Installation and usage:

	1- CFG method (recommended)
    - Place in scripts/maps/<your map folder>/
    - Add to your main map script header (recommended at the bottom of all the #include):
    #include "info_itemswap"
	- Add to the map .cfg file AFTER the map_script line:
	as_command itemswap weapon_olditem,weapon_newitem1;item_newitem2;ammo_newitem3
	
	Example: as_command itemswap weapon_crowbar,weapon_shovel;weapon_pipewrench;weapon_custom
	
	The keyvalues simply follow this format: 
	"<old item classname>" for the key (can be a default weapon, ammo or item, or even a custom one)
	"<new item classname>" for the value (can be a default weapon, ammo or item, or even a custom one)

	Note: weapon_9mmAR, ammo_9mmAR and ammo_ARgrenades (the only classnames with capital letters) can also be written in lowercase
	
    Important for swapping items from the map cfg:
    - Nothing needs to be called in MapInit
	- Parameters are written without spaces
    - All the cfg lines end up in one single info_itemswap entity, because the script only supports one list of swaps at a time
    - If the same item is written in more than one line, the new items of all the lines are put together in one random pick
    - Don't combine this with an info_itemswap placed in the map or with the ItemSwap dictionary function on the same map
	
	OR 
	
	2- Dictionary method
    - Place in scripts/maps/<your map folder>/
    - Add to your map cfg:
    map_script <your map folder>/info_itemswap
	- Write the function "ItemSwap" in MapInit: "bool ItemSwap(dictionary dictItems)"
	Example:
	    dictionary dictGuns = {
		{ "weapon_crowbar",	"weapon_knife;weapon_pipewrench" },
        { "weapon_displacer", "weapon_redeemer" }
	};
    ItemSwap( dictGuns );
	
    OR
	
	3- Map entity method
    - Place in scripts/maps/<your map folder>/
    - Add to your main map script header (recommended at the bottom of all the #include):
    #include "info_itemswap"
    - Create an info_itemswap entity in the map, follow this template entity:
    !!EPAIRS
    "classname" "info_itemswap"
    "weapon_9mmAR" "weapon_m16"
    "ammo_9mmAR" "ammo_556clip"
    "weapon_crossbow" "weapon_sniperrifle"
    "ammo_crossbow" "ammo_762"
	
    NOTE: Removing this entity, via killtarget, will disable swapping, but it will not undo swaps that have already been done.
	
*/

enum infoitemswapflags
{
    SF_INVERT_FILTER = 1 << 0
};

bool blInfoItemSwapRegistered = RegisterInfoItemSwap();

bool RegisterInfoItemSwap()
{
    g_CustomEntityFuncs.RegisterCustomEntity( "info_itemswap", "info_itemswap" );
    return g_CustomEntityFuncs.IsCustomEntity( "info_itemswap" );
}

// Swap items globally, called in MapInit
// The dictionary is turned into ItemMapping objects and given to the array overload below. Several calls add up to the same list
bool ItemSwap(dictionary dictItems)
{
    const array<string>@ pKeys = dictItems.getKeys();

    for( uint i = 0; i < pKeys.length(); i++ )
    {
        string strTo;

        if( dictItems.get( pKeys[i], strTo ) )
            IM_SWAP_ITEMS.insertLast( ItemMapping( ItemSwapClassname( pKeys[i] ), strTo ) );
    }

    return ItemSwap( IM_SWAP_ITEMS );
}

// The classnames that have capital letters, with their real spelling. Single source of truth: add any new one here and in ItemSwapClassname
// The game accepts "weapon_9mmar" as well as "weapon_9mmAR", but the script and the game's own remapping of the player's starting weapons compare classnames exactly
const string
    CN_SMG = "weapon_9mmAR",
    CN_SMG_MAG = "ammo_9mmAR",
    CN_ARGRENADES = "ammo_ARgrenades";
	
// If the given classname is one of the names above, written in any letter case, the real spelling is returned. Any other classname is returned as it is
string ItemSwapClassname(const string& in strClassname)
{
    // ICompare compares without caring about letter case and doesn't change either string
    if( strClassname.ICompare( CN_SMG ) == 0 )
        return CN_SMG;

    if( strClassname.ICompare( CN_SMG_MAG ) == 0 )
        return CN_SMG_MAG;

    if( strClassname.ICompare( CN_ARGRENADES ) == 0 )
        return CN_ARGRENADES;

    return strClassname;
}


// The swaps given by the ItemSwap dictionary function and by the map cfg lines ("as_command itemswap <old item>,<new item>")

// the info_itemswap entity uses this same array, it is not a copy
array<ItemMapping@> IM_SWAP_ITEMS; 

// the info_itemswap entity created by the ItemSwap overload below 
EHandle hItemSwap;    
              
// Same as ItemSwap dictionary above, but takes the mappings as an array of ItemMapping. The entity is created the first time, and keeps using the same array.
// Call this again after adding more mappings to the array, so the entity prepares the new ones and the game gets the updated list
bool ItemSwap(array<ItemMapping@>@ pMappings)
{
    if( pMappings is null || !g_CustomEntityFuncs.IsCustomEntity( "info_itemswap" ) )
        return false;

    if( !hItemSwap )
        hItemSwap = g_EntityFuncs.CreateEntity( "info_itemswap" );

    info_itemswap@ pSwap = cast<info_itemswap@>( CastToScriptClass( hItemSwap.GetEntity() ) );

    if( pSwap is null )
        return false;

    pSwap.SetMappings( pMappings );

    return true;
}

// Runs for every "as_command itemswap" line in the cfg
void ItemSwapAddCallback(const CCommand@ args)
{
    string strArgs = args.GetArgumentsString();
	
	// the string comes with potential whitespace at its ends so we trim
    strArgs.Trim(); 

    const array<string> STR_PAIR = strArgs.Split( "," );

    if( STR_PAIR.length() != 2 )
        return;

    IM_SWAP_ITEMS.insertLast( ItemMapping( ItemSwapClassname( STR_PAIR[0] ), STR_PAIR[1] ) );
    ItemSwap( IM_SWAP_ITEMS );
}

CConCommand cmdItemSwapAdd( "itemswap", "Adds an item swap: itemswap <old item classname>,<new item classname>[;<another new item for a random pick>]", @ItemSwapAddCallback );

final class info_itemswap : ScriptBaseEntity
{
    private array<ItemMapping@>@ IM_ITEMS = array<ItemMapping@>();
    private dictionary dictRandItemsTable;

    bool KeyValue(const string& in szKey, const string& in szValue)
    {
        if( IM_ITEMS.findByRef( ItemMapping( szKey, szValue ) ) < 0 )
            IM_ITEMS.insertLast( ItemMapping( ItemSwapClassname( szKey ), szValue ) );
        else
            return BaseClass.KeyValue( szKey, szValue );

        return true;
    }

    // The body of the Precache loop, moved here unchanged so Precache and SetMappings can share it
    private void PrepareMapping(uint w)
    {
        if( IM_ITEMS[w].get_To() == "" )
            return;
			
        // handle randomised to-mappings for ItemMapping
        if( IM_ITEMS[w].get_To().Find( ";" ) != String::INVALID_INDEX )
        {
            array<string> randSelection = IM_ITEMS[w].get_To().Split( ";" );

            if( randSelection.length() > 0 )
            {
                dictRandItemsTable[IM_ITEMS[w].get_From()] = randSelection;
                @IM_ITEMS[w] = ItemMapping( IM_ITEMS[w].get_From(), randSelection[Math.RandomLong( 0, randSelection.length() - 1 )] );
            }
        }
		
        // Probably unecessary?
        g_Game.PrecacheOther( IM_ITEMS[w].get_To() );
    }

    void Precache()
    {   
        for( uint w = 0; w < IM_ITEMS.length(); w++ )
            PrepareMapping( w );

        BaseClass.Precache();
    }

    // Uses the given array as the list of mappings, instead of the entity's own. The array is shared, not copied, so mappings added to it later are seen by the entity
    // Calling this again after adding mappings prepares the new ones and gives the updated list to the game
    void SetMappings(array<ItemMapping@>@ pMappings)
    {
        if( pMappings is null )
            return;

        @IM_ITEMS = pMappings;

        for( uint w = 0; w < IM_ITEMS.length(); w++ )
            PrepareMapping( w );

        g_ClassicMode.SetItemMappings( @IM_ITEMS );
    }

    void Spawn()
    {
        self.Precache();

        self.pev.movetype   = MOVETYPE_NONE;
        self.pev.solid      = SOLID_NOT;
        self.pev.effects    |= EF_NODRAW;
        g_EntityFuncs.SetOrigin( self, self.pev.origin );

        g_ClassicMode.SetItemMappings( @IM_ITEMS );
        g_ClassicMode.ForceItemRemap( g_Hooks.RegisterHook( Hooks::PickupObject::Materialize, MaterializeHook( this.SwapItem ) ) );

        BaseClass.Spawn();
    }

    bool CanReplace(string strTargetname)
    {
        if( self.pev.target == "" )
            return true;

        return !self.pev.SpawnFlagBitSet( SF_INVERT_FILTER ) ? self.pev.target == strTargetname : self.pev.target != strTargetname;
    }

    HookReturnCode SwapItem(CBaseEntity@ pOldItem)
    {
        if( pOldItem is null || !CanReplace( pOldItem.GetTargetname() ) ) 
            return HOOK_CONTINUE;

        const string strOldClassname = ItemSwapClassname( pOldItem.GetClassname() );

        for( uint w = 0; w < IM_ITEMS.length(); w++ )
        {
            if( strOldClassname != IM_ITEMS[w].get_From() || IM_ITEMS[w].get_To() == "" )
                continue;

            string strNewItem = IM_ITEMS[w].get_To();
			
            // handle randomised to-mappings for spawned items
            if( dictRandItemsTable.exists( strOldClassname ) )
            {
                array<string> randSelection = cast<array<string>>( dictRandItemsTable[strOldClassname] );

                if( randSelection.length() > 0 )
                    strNewItem = randSelection[Math.RandomLong( 0, randSelection.length() - 1 )];
            }

            CBaseEntity@ pNewItem = g_EntityFuncs.Create( strNewItem, pOldItem.pev.origin, pOldItem.pev.angles, true );

            if( pNewItem is null ) 
                continue;

            pNewItem.pev.spawnflags = pOldItem.pev.spawnflags;
            pNewItem.pev.movetype = pOldItem.pev.movetype;
            pNewItem.pev.rendermode = pNewItem.m_iOriginalRenderMode = pOldItem.m_iOriginalRenderMode;
            pNewItem.pev.renderfx = pNewItem.m_iOriginalRenderFX = pOldItem.m_iOriginalRenderFX;
            pNewItem.pev.renderamt = pNewItem.m_flOriginalRenderAmount = pOldItem.m_flOriginalRenderAmount;
            pNewItem.pev.rendercolor = pNewItem.m_vecOriginalRenderColor = pOldItem.m_vecOriginalRenderColor;

            if( pOldItem.GetTargetname() != "" )
                pNewItem.pev.targetname = pOldItem.GetTargetname();

            if( pOldItem.pev.target != "" )
                pNewItem.pev.target = pOldItem.pev.target;

            if( pOldItem.pev.netname != "" )
                pNewItem.pev.netname = pOldItem.pev.netname;

            CBasePlayerWeapon@
                pOldWeapon = cast<CBasePlayerWeapon@>( pOldItem ), 
                pNewWeapon = cast<CBasePlayerWeapon@>( pNewItem );

            if( pOldWeapon !is null && pNewWeapon !is null )
            {
                pNewWeapon.m_flDelay = pOldWeapon.m_flDelay;
                pNewWeapon.m_bExclusiveHold = pOldWeapon.m_bExclusiveHold;

                if( pOldWeapon.m_iszKillTarget != "" )
                    pNewWeapon.m_iszKillTarget = pOldWeapon.m_iszKillTarget;
            }

            if( g_EntityFuncs.DispatchSpawn( pNewItem.edict() ) < 0 )
                continue;

            g_EntityFuncs.Remove( pOldItem );
        }
        
        return HOOK_CONTINUE;
    }

    void UpdateOnRemove()
    {
        g_Hooks.RemoveHook( Hooks::PickupObject::Materialize, MaterializeHook( this.SwapItem ) );
        g_ClassicMode.SetItemMappings( null );
    }
};
