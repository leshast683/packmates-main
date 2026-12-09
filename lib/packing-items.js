// ═══════════════════════════════════════════════════════════════
//  SHARED PACKING ITEM DATABASE — single source of truth.
//
//  Previously duplicated three times (packing-list.js, tripPreview.html's
//  own inline copy, and an unused orphaned packing-data.js), each of
//  which had drifted from the others — different items, different match
//  predicates (some used `.when()`, some `.suggest()`), tripPreview.html's
//  copy was missing the `windy`/`cruise` profile flags entirely, and it
//  read/wrote packing state from different (non-trip-scoped!) localStorage
//  keys than the real packing list page. Net effect: the sidebar packing
//  panel on a trip's preview page and the actual packing-list.html page
//  could show genuinely different items for the same trip.
//
//  Loaded by both packing-list.html and tripPreview.html, before their
//  own page scripts.
// ═══════════════════════════════════════════════════════════════
const ITEM_DB = {
    'Essentials': [
        { name: 'Passport',              suggest: p => p.isInternational },
        { name: 'ID',                    suggest: p => true },
        { name: 'Cash',                  suggest: p => true },
        { name: 'Credit Card',           suggest: p => true },
        { name: 'Phone',                 suggest: p => true },
        { name: 'Charger',               suggest: p => true },
        { name: 'Headphones',            suggest: p => true },
        { name: 'Power Bank', shared: true,            suggest: p => true },
        { name: 'Keys',                  suggest: p => true },
        { name: 'Sleep Mask',            suggest: p => true },
        { name: 'Neck Pillow',           suggest: p => true },
        { name: 'Hand Sanitizer',        suggest: p => true },
        { name: 'Prescription Medication', suggest: p => true },
        { name: 'Vitamins',              suggest: p => true },
        { name: 'Book',                  suggest: p => true },
        { name: 'Prescription Glasses',  suggest: p => true },
        { name: 'Allergy Medication',    suggest: p => p.springAllergy },
    ],
    'Toiletries': [
        { name: 'Toothbrush',  suggest: p => true },
        { name: 'Toothpaste',  suggest: p => true },
        { name: 'Shampoo',     suggest: p => true },
        { name: 'Conditioner', suggest: p => true },
        { name: 'Body Wash',   suggest: p => true },
        { name: 'Deodorant',   suggest: p => true },
        { name: 'Razor',       suggest: p => true },
        { name: 'Nail Clippers', suggest: p => true },
        { name: 'Face Mask',   suggest: p => true },
        { name: 'Eye Patches', suggest: p => true },
        { name: 'Contact Lenses', suggest: p => true },
        { name: 'Moisturizer', suggest: p => true },
        { name: 'Sunscreen', shared: true,   suggest: p => p.hot || p.beach || p.hiking || p.camping },
        { name: 'Lip Balm',    suggest: p => p.cold || p.snowy || p.windy || p.ski },
        { name: 'Hair Brush',         suggest: p => true },
        { name: 'Hairspray',          suggest: p => true },
        { name: 'Comb',               suggest: p => true },
        { name: 'Mouthwash',          suggest: p => true },
        { name: 'Makeup Remover',     suggest: (p, g) => g !== 'male' },
        { name: 'Makeup Wipes',       suggest: (p, g) => g !== 'male' },
        { name: 'Antibacterial Wipes',suggest: p => true },
        { name: 'Q-Tips', shared: true,             suggest: p => true },
        { name: 'Floss',              suggest: p => true },
        { name: 'Hand Cream', shared: true,         suggest: p => true },
        { name: 'Moisturizing Mist', suggest: (p, g) => g !== 'male' },
        { name: 'Perfume/Cologne',    suggest: p => true },
        { name: 'Makeup',                    suggest: (p, g) => g !== 'male' },
        { name: 'Feminine Hygiene Products', suggest: (p, g) => g !== 'male' },
        { name: 'Shaving Cream',             suggest: (p, g) => g !== 'female' },
        { name: 'Hair Gel',                  suggest: (p, g) => g !== 'female' },
    ],
    'Accessories': [
        // Earrings/Bracelet/Ring now have both male and female icon art
        // (see packing-icons.js), so they're shown to everyone - the icon
        // itself adapts to the user's gender (defaulting nonbinary/unset to
        // the female variant). Chain/Necklace stayed as two separate
        // gendered items instead, per how the icons were provided - Chain
        // is strictly male-only so nonbinary users get only Necklace, not
        // both.
        { name: 'Earrings', suggest: p => true },
        { name: 'Chain',    suggest: (p, g) => g === 'male' },
        { name: 'Necklace', suggest: (p, g) => g !== 'male' },
        { name: 'Bracelet', suggest: p => true },
        { name: 'Ring',     suggest: p => true },
        { name: 'Glasses Case', suggest: p => true },
    ],
    'Clothing': [
        { name: 'T-Shirts', per: 'day',           suggest: p => true },
        { name: 'Tank Tops', per: 'day',          suggest: p => p.hot || p.beach || p.gym },
        { name: 'Long Sleeve Shirts', per: 'day', suggest: p => !p.hot || p.hiking || p.camping },
        { name: 'Button-Down Shirts', per: 'day', suggest: p => p.business },
        { name: 'Blouse', per: 'day',             suggest: (p, g) => g !== 'male' && (p.business || p.hot) },
        { name: 'Hoodie',             suggest: p => !p.hot && !p.beach },
        { name: 'Cardigan',           suggest: p => !p.hot || p.business },
        { name: 'Sweater',            suggest: p => p.cold || p.snowy },
        { name: 'Jeans', per: 'few',              suggest: p => !p.hot && !p.beach },
        { name: 'Pants', per: 'few',              suggest: p => !p.beach || p.business || p.hiking },
        { name: 'Sweatpants', per: 'few',         suggest: p => p.gym || p.camping },
        { name: 'Leggings', per: 'few',           suggest: (p, g) => g !== 'male' && (p.gym || p.hiking || p.cold) },
        { name: 'Shorts', per: 'few',             suggest: p => p.hot || p.beach || p.gym },
        { name: 'Skirt', per: 'few',              suggest: (p, g) => g !== 'male' && (p.hot || p.beach || (p.business && !p.cold)) },
        { name: 'Dress',              suggest: (p, g) => g !== 'male' && (p.hot || p.beach || (p.business && !p.cold)) },
        { name: 'Sarong',             suggest: (p, g) => g !== 'male' && p.sarongDest },
        { name: 'Rain Jacket',        suggest: p => p.rainy || p.hiking || p.camping },
        { name: 'Coat',               suggest: p => p.cold && !p.freezing },
        { name: 'Underwear', per: 'day',          suggest: p => true },
        { name: 'Sports Bra', per: 'day',         suggest: (p, g) => g !== 'male' && (p.gym || p.beach || p.hiking || p.swimming) },
        { name: 'Socks', per: 'day',              suggest: p => true },
        { name: 'Thermal Underwear',  suggest: p => p.freezing || p.ski },
        { name: 'Pajamas', per: 'few',            suggest: p => true },
        { name: 'Scarf',              suggest: p => p.cold || p.snowy },
        { name: 'Gloves',             suggest: p => p.ski },
        { name: 'Beanie',             suggest: p => p.cold || p.snowy || p.ski },
        { name: 'Wool Socks', per: 'day',         suggest: p => p.bitterCold || p.ski },
        { name: 'Beret',              suggest: (p, g) => g !== 'male' },
        { name: 'Bra', per: 'day',                suggest: (p, g) => g !== 'male' },
        { name: 'Tracksuit',          suggest: p => p.gym || p.camping },
        { name: 'Robe',               suggest: p => false },
        { name: 'Headband',           suggest: (p, g) => g !== 'male' },
        { name: 'Purse',              suggest: (p, g) => g !== 'male' },
        { name: 'Lingerie',           suggest: (p, g) => g !== 'male' },
        { name: 'High-Waisted Jeans', suggest: (p, g) => g !== 'male' },
        { name: 'Belt',               suggest: p => true },
    ],
    'Shoes': [
        { name: 'Sneakers',         suggest: p => true },
        { name: 'Running Shoes',    suggest: p => p.gym || p.hiking },
        { name: 'Sandals',          suggest: p => p.hot || p.beach },
        { name: 'Platform Sandals', suggest: (p, g) => g !== 'male' && (p.hot || p.beach) },
        { name: 'Flip Flops',       suggest: p => p.beach || p.swimming },
        { name: 'Pool Slides',      suggest: p => p.swimming },
        { name: 'Loafers',          suggest: p => p.business || (!p.hiking && !p.beach && !p.cold) },
        { name: 'Boots',            suggest: p => p.cold && !p.freezing },
        { name: 'Platform Boots',   suggest: (p, g) => g !== 'male' && !p.beach },
        { name: 'Heels',            suggest: (p, g) => g !== 'male' && !p.cold },
        { name: 'Ballet Flats',     suggest: (p, g) => g !== 'male' && !p.hiking && !p.cold },
        { name: 'Crocs',            suggest: p => p.beach || p.camping },
        { name: 'Tennis Shoes',     suggest: p => p.gym },
        { name: 'Walking Shoes',    suggest: p => p.citySightseeing || p.themePark },
    ],
    'Electronics': [
        { name: 'Laptop',            suggest: p => true },
        { name: 'Laptop Charger',    suggest: p => true },
        { name: 'Power Bank', shared: true,        suggest: p => true },
        { name: 'Camera', shared: true,            suggest: p => true },
        { name: 'Action Camera', shared: true,     suggest: p => true },
        { name: 'Hair Straightener', suggest: (p, g) => g !== 'male' },
        { name: 'Selfie Stick', shared: true,      suggest: p => true },
        { name: 'Hair Dryer',        suggest: p => true },
        { name: 'Travel Adapter',    suggest: p => p.isInternational },
        { name: 'E-Reader', shared: true,          suggest: p => true },
    ],
    'Business Trip': [
        { name: 'Dress Shirts', per: 'day',   suggest: p => p.business },
        { name: 'Dress Pants', per: 'few',    suggest: p => p.business },
        { name: 'Blazer',         suggest: p => p.business },
        { name: 'Suit',           suggest: (p, g) => g !== 'female' && p.business },
        { name: 'Pencil Skirt',   suggest: (p, g) => g !== 'male' && p.business },
        { name: 'Dress Shoes',    suggest: p => p.business },
        { name: 'Tie',            suggest: (p, g) => g !== 'female' && p.business },
        { name: 'Business Cards', suggest: p => p.business },
        { name: 'Notebook',       suggest: p => p.business },
    ],
    'Gym': [
        { name: 'Workout Clothes', per: 'few', suggest: p => p.gym },
        { name: 'Sports Shoes',    suggest: p => p.gym },
        { name: 'Gym Towel',       suggest: p => p.gym },
        { name: 'Water Bottle',    suggest: p => p.gym },
        { name: 'Electrolyte Packets', suggest: p => p.gym },
        { name: 'Gym Bag',         suggest: p => p.gym },
        { name: 'Ankle Socks', per: 'day',     suggest: p => p.gym },
        { name: 'Yoga Mat',        suggest: (p, g) => g !== 'male' && p.gym },
        { name: 'Protein Shaker',  suggest: p => p.gym },
    ],
    'Beach': [
        { name: 'Swimming Trunks', suggest: (p, g) => g !== 'female' && p.beach },
        { name: 'Bikini',          suggest: (p, g) => g !== 'male' && p.beach },
        { name: 'Swimsuit',       suggest: (p, g) => g !== 'male' && p.beach },
        { name: 'Beach Towel', suggest: p => p.beach },
        { name: 'Sunglasses',  suggest: p => p.beach },
        { name: 'Sun Hat',     suggest: p => p.beach },
        { name: 'Sunscreen', shared: true,   suggest: p => p.beach },
        { name: 'Tote Bag',            suggest: p => p.beach },
        { name: 'Waterproof Phone Case',suggest: p => p.beach },
        { name: 'Aloe Vera Gel', shared: true,        suggest: p => p.beach },
        { name: 'Snorkel Set',          suggest: p => p.beach },
        { name: 'Portable Speaker', shared: true,     suggest: p => p.beach },
        { name: 'UV Protection Shirt',  suggest: p => p.beach },
    ],
    'Swimming': [
        { name: 'Goggles',    suggest: p => p.swimming },
        { name: 'Swim Cap',   suggest: p => p.swimming },
        { name: 'Aqua Shoes',  suggest: p => p.swimming },
        { name: 'Waterproof Phone Case', suggest: p => p.swimming },
    ],
    'Snow Sports': [
        { name: 'Thermal Underwear', suggest: p => p.ski },
        { name: 'Ski Jacket',         suggest: p => p.ski },
        { name: 'Ski Pants',          suggest: p => p.ski },
        { name: 'Gloves',             suggest: p => p.ski },
        { name: 'Beanie',             suggest: p => p.ski },
        { name: 'Ski Goggles',         suggest: p => p.ski },
        { name: 'Wool Socks',         suggest: p => p.ski },
        { name: 'Ski Boots',          suggest: p => p.ski },
        { name: 'First Aid Kit', shared: true, suggest: p => p.ski },
    ],
    'Hiking': [
        { name: 'Hiking Boots',    suggest: p => p.hiking },
        { name: 'Hiking Socks', per: 'day',    suggest: p => p.hiking },
        { name: 'Backpack',        suggest: p => p.hiking },
        { name: 'Rain Jacket',     suggest: p => p.hiking && p.rainy },
        { name: 'Waterproof Backpack Cover', suggest: p => p.hiking && p.rainy },
        { name: 'Sunscreen', shared: true,       suggest: p => p.hiking },
        { name: 'Insect Repellent', shared: true,suggest: p => p.hiking },
        { name: 'Snacks',          suggest: p => p.hiking },
        { name: 'Hydration Pack',       suggest: p => p.hiking },
        { name: 'First Aid Kit', shared: true,        suggest: p => p.hiking },
        { name: 'Band-Aids', shared: true,            suggest: p => p.hiking },
        { name: 'Portable Speaker', shared: true,      suggest: p => p.hiking },
    ],
    'Camping': [
        { name: 'Tent', shared: true,            suggest: p => p.camping },
        { name: 'Sleeping Bag',    suggest: p => p.camping },

        { name: 'Camp Stove', shared: true,      suggest: p => p.camping },
        { name: 'Food',            suggest: p => p.camping },
        { name: 'Backpack',        suggest: p => p.camping },
        { name: 'Snacks',          suggest: p => p.camping },
        { name: 'Insect Repellent', shared: true, suggest: p => p.camping },
        { name: 'First Aid Kit', shared: true,    suggest: p => p.camping },
        { name: 'Firestarter', shared: true,      suggest: p => p.camping },
        { name: 'Portable Speaker', shared: true, suggest: p => p.camping },
    ],
    'Rainy Weather': [
        { name: 'Umbrella', shared: true,                  suggest: p => p.rainy },
        { name: 'Rain Jacket',               suggest: p => p.rainy },
        { name: 'Waterproof Backpack Cover', suggest: p => p.rainy },
        { name: 'Poncho',                    suggest: p => p.rainy },
        { name: 'Trench Coat',               suggest: (p, g) => g !== 'male' && p.rainy },
        { name: 'Rain Boots',                suggest: p => p.rainy },
    ],
    'Hot & Sunny Weather': [
        { name: 'Sunglasses',   suggest: p => p.hot },
        { name: 'Sun Hat',      suggest: p => p.hot },
        { name: 'Reusable Water Bottle', suggest: p => p.hot },
        { name: 'Visor',        suggest: p => p.hot },
        { name: 'Aloe Vera Gel', shared: true, suggest: p => p.hot },
        { name: 'Portable Fan', shared: true, suggest: p => p.hot },
    ],
    'Snowy Weather': [
        { name: 'Scarf',              suggest: p => p.snowy },
        { name: 'Snow Boots',         suggest: p => p.snowy },
        { name: 'Thermal Underwear',  suggest: p => p.snowy },
        { name: 'Heavy Puffer Jacket',suggest: p => p.snowy },
    ],
    'Windy Weather': [
        { name: 'Lip Balm',           suggest: p => p.windy },
        { name: 'Windbreaker Jacket', suggest: p => p.windy },
        { name: 'Hair Ties',          suggest: (p, g) => g !== 'male' && p.windy },
        { name: 'Eye Drops', shared: true,          suggest: p => p.windy },
    ],
    // Every item here is `p.cold` alone. Snow implies cold - the builder
    // sets `cold` when the forecast says snow - so these still fire on a
    // snowy trip without each rule having to repeat `|| p.snowy`.
    'Cold Weather': [
        { name: 'Warm Boots',        suggest: p => p.freezing && !p.snowy },
        { name: 'Beanie',            suggest: p => p.cold },
        { name: 'Ear Muffs',         suggest: p => p.freezing },
        { name: 'Scarf',             suggest: p => p.cold },
        { name: 'Heavy Coat',        suggest: p => p.freezing },
        { name: 'Wool Socks',        suggest: p => p.bitterCold },
        { name: 'Thermal Underwear', suggest: p => p.freezing },
        { name: 'Hoodie',            suggest: p => p.cold },
        { name: 'Mittens',           suggest: p => p.freezing },
    ],
    'Night Out': [
        { name: 'Dress',                 suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Mini Dress',            suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Maxi Dress',            suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Cocktail Dress',        suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Heels',                 suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Dress Shoes',           suggest: (p, g) => g !== 'female' && p.nightOut },
        { name: 'Polo Shirt', per: 'few',            suggest: (p, g) => g !== 'female' && p.nightOut },
        { name: 'Blazer',                suggest: p => p.nightOut },
        { name: 'Clutch Purse',          suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Perfume/Cologne',       suggest: p => p.nightOut },
        { name: 'Makeup Kit',            suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Watch',                 suggest: p => p.nightOut },
        { name: 'Fashion Tape', shared: true,          suggest: (p, g) => g !== 'male' && p.nightOut },
        { name: 'Jumpsuit',              suggest: p => p.nightOut },
    ],
    'Baby': [
        { name: 'Diapers', shared: true,               suggest: p => p.baby },
        { name: 'Baby Wipes', shared: true,            suggest: p => p.baby },
        { name: 'Baby Bottle', shared: true,           suggest: p => p.baby },
        { name: 'Baby Clothes', shared: true,          suggest: p => p.baby },
        { name: 'Diaper Bag', shared: true,            suggest: p => p.baby },
        { name: 'Stroller', shared: true,              suggest: p => p.baby },
        { name: 'Portable Baby Monitor', shared: true, suggest: p => p.baby },
        { name: 'Crayons', shared: true,               suggest: p => p.baby },
        { name: 'Swim Diapers', shared: true,          suggest: p => p.baby && (p.beach || p.swimming) },
        { name: 'Baby Carrier', shared: true,          suggest: p => p.baby },
        { name: 'Pacifiers & Teethers',  suggest: p => p.baby },
        { name: 'Baby Formula', shared: true,          suggest: p => p.baby },
        { name: 'Baby-Safe Sunscreen', shared: true,   suggest: p => p.baby && (p.beach || p.swimming) },
        { name: 'Favorite Toy', shared: true,          suggest: p => p.baby },
        { name: 'Travel Potty Seat', shared: true,     suggest: p => p.baby },
    ],
    'Theme Park': [
        { name: 'Sneakers',     suggest: p => p.themePark },
        { name: 'Sunscreen', shared: true,    suggest: p => p.themePark && p.hot },
        { name: 'Sunglasses',   suggest: p => p.themePark },
        { name: 'Sun Hat',      suggest: p => p.themePark && p.hot },
        { name: 'Power Bank', shared: true,   suggest: p => p.themePark },
        { name: 'Camera', shared: true,       suggest: p => p.themePark },
        { name: 'Backpack',     suggest: p => p.themePark },
        { name: 'Snacks',       suggest: p => p.themePark },
        { name: 'Fanny Pack',   suggest: p => p.themePark },
        { name: 'Blister Bandages', shared: true, suggest: p => p.themePark },
        { name: 'Park Ticket',  suggest: p => p.themePark },
        { name: 'Crossbody Bag', suggest: p => p.themePark },
    ],
    'Festival': [
        { name: 'Tent', shared: true,         suggest: p => p.festival },
        { name: 'Sleeping Bag', suggest: p => p.festival },
        { name: 'Sunscreen', shared: true,    suggest: p => p.festival && p.hot },
        { name: 'Sunglasses',   suggest: p => p.festival },
        { name: 'Sun Hat',      suggest: p => p.festival && p.hot },
        { name: 'Power Bank', shared: true,   suggest: p => p.festival },
        { name: 'Raincoat',     suggest: p => p.festival && p.rainy },
        { name: 'Fanny Pack',   suggest: p => p.festival },
        { name: 'Clear Backpack',  suggest: p => p.festival },
        { name: 'Bandana',         suggest: p => p.festival },
        { name: 'Cowboy Hat',      suggest: p => p.festival },
        { name: 'Ear Plugs', shared: true,       suggest: p => p.festival },
        { name: 'Body Glitter', shared: true,    suggest: p => p.festival },
        { name: 'Folding Hand Fan', shared: true, suggest: p => p.festival },
        { name: 'Wristband',        suggest: p => p.festival },
        { name: 'Crossbody Bag',    suggest: p => p.festival },
    ],
    'Road Trip': [
        { name: 'Sunglasses',     suggest: p => p.roadTrip },
        { name: 'Power Bank', shared: true,     suggest: p => p.roadTrip },
        { name: 'Camera', shared: true,         suggest: p => p.roadTrip },
        { name: 'Headphones',     suggest: p => p.roadTrip },
        { name: 'Snacks',         suggest: p => p.roadTrip },
        { name: 'Car Charger', shared: true,    suggest: p => p.roadTrip },
        { name: 'First Aid Kit', shared: true,  suggest: p => p.roadTrip },
        { name: 'Travel Pillow',  suggest: p => p.roadTrip },
        { name: 'Car Blanket', shared: true,    suggest: p => p.roadTrip && p.cold },
        { name: 'Car Sunshade', shared: true,      suggest: p => p.roadTrip && p.hot },
        { name: 'Paper Maps', shared: true,        suggest: p => p.roadTrip },
        { name: 'Baby Car Seat', shared: true,     suggest: p => p.roadTrip && p.baby },
    ],
    'City Sightseeing': [
        { name: 'Sneakers',          suggest: p => p.citySightseeing },
        { name: 'Camera', shared: true,            suggest: p => p.citySightseeing },
        { name: 'Sunglasses',        suggest: p => p.citySightseeing },
        { name: 'Sun Hat',           suggest: p => p.citySightseeing && p.hot },
        { name: 'Sunscreen', shared: true,         suggest: p => p.citySightseeing && p.hot },
        { name: 'Power Bank', shared: true,        suggest: p => p.citySightseeing },
        { name: 'Backpack',          suggest: p => p.citySightseeing },
        { name: 'Raincoat',          suggest: p => p.citySightseeing && p.rainy },
        { name: 'Travel Guidebook', shared: true,  suggest: p => p.citySightseeing },
        { name: 'Portable Umbrella', shared: true,  suggest: p => p.citySightseeing && p.rainy },
    ],
    'Dining': [
        { name: 'Dress',              suggest: (p, g) => g !== 'male' && p.dining },
        { name: 'Dress Shoes',        suggest: (p, g) => g !== 'female' && p.dining },
        { name: 'Blazer',             suggest: p => p.dining },
        { name: 'Button-Down Shirts', suggest: (p, g) => g !== 'female' && p.dining },
        { name: 'Dress Pants',        suggest: (p, g) => g !== 'female' && p.dining },
        { name: 'Heels',              suggest: (p, g) => g !== 'male' && p.dining },
        { name: 'Tie',                suggest: (p, g) => g !== 'female' && p.dining },
    ],
    'Cruise': [
        { name: 'Matching Set',              suggest: p => p.cruise },
        { name: 'Beach Kimono',              suggest: p => p.cruise },
        { name: 'Floral Top',                suggest: p => p.cruise },
        { name: 'Panama Hat',                suggest: p => p.cruise },
        { name: 'Motion Sickness Medication', shared: true, suggest: p => p.cruise },
        { name: 'Waterproof Sandals',         suggest: p => p.cruise },
    ],
};

// ═══════════════════════════════════════════════════════════════
//  DESTINATION LISTS
// ═══════════════════════════════════════════════════════════════
const BEACH_DESTS    = ['miami','hawaii','bali','cancun','maldives','ibiza','florida','bahamas','caribbean','phuket','tulum','cabo','st. lucia','dominican','jamaica','aruba','barbados','key west','malibu','santa monica','san diego','costa rica','rio','kopaonik'];
const SKI_DESTS      = ['aspen','vail','whistler','verbier','zermatt','alps','jackson hole','tahoe','banff','park city','breckenridge','steamboat','telluride','killington','courchevel'];
const SARONG_DESTS   = ['bali','thailand','sri lanka','malaysia','maldives','philippines','fiji','tanzania','kenya','seychelles','mauritius'];
// Destination-name weather guessing (an "always cold" list, a "rainy
// cities" list, a "four-season cities snow in Dec/Jan/Feb" rule, etc.)
// used to seed hot/cold/snowy/rainy/windy before any real forecast was
// available, and that guess could still win even once a real one was.
// That's how a December Lisbon trip at 45-63°F with no snow in the
// actual forecast ended up with "Cold"/"Snowy"/"Windy" tags and snow
// boots/a puffer jacket/hand warmers suggested — the city-name/month
// rule, not the real weather. Removed entirely: every destination's
// weather flags now come only from the real forecast below (or stay
// false if none was ever recorded), never from its name or the month.
// BEACH_DESTS/SKI_DESTS/SARONG_DESTS above are unrelated to weather —
// they drive the beach/ski *activity* flags and the sarong suggestion,
// which legitimately depend on where you're going, not what today's
// forecast says.

// ═══════════════════════════════════════════════════════════════
//  TRIP PROFILE BUILDER
// ═══════════════════════════════════════════════════════════════
function buildTripProfile(tripData) {
    const dest  = (tripData.destination || '').toLowerCase();
    // fromDate is a <input type="date"> value, always "YYYY-MM-DD" - parsed
    // via new Date(...).getMonth() this used to silently shift by a day in
    // any timezone behind UTC (e.g. "2026-06-01" parses as UTC midnight,
    // which is still May 31 evening in US timezones), throwing off
    // month-boundary logic like springAllergy below. Slicing the string
    // directly sidesteps Date/timezone parsing entirely.
    const month = tripData.fromDate ? parseInt(tripData.fromDate.slice(5, 7), 10) : null;
    const sel   = tripData.activityCategories || [];

    const isBeachDest    = BEACH_DESTS.some(k => dest.includes(k));
    const isSkiDest      = SKI_DESTS.some(k => dest.includes(k));
    const sarongDest     = SARONG_DESTS.some(k => dest.includes(k));

    // Weather flags: real forecast only, never a destination-name or
    // month guess (see the removed destination lists above). Default to
    // false — "no known weather hazard" — rather than guessing, when
    // there's no real data to go on at all.
    let hot = false, cold = false, snowy = false, rainy = false, windy = false;
    /* `cold` alone had to cover both "5C and drizzly" and "-15C and
       blowing", so a Lisbon trip at 41-66F was told to pack mittens, ear
       muffs, thermal underwear and snow boots. Same shape of mistake as
       cold-implies-snow: one flag standing in for two very different
       situations. `freezing` is the lower tier; `cold` now just means a
       coat and a sweater. */
    let freezing = false;
    /* Colder again than `freezing`: below -5C, where wool on your feet
       stops being optional. Kept separate so a -1C city break doesn't
       inherit gear meant for a genuinely bitter one. */
    let bitterCold = false;

    // Real forecast, captured once at trip creation (newTrip.html's
    // fetchWeatherData/weatherToTags) for the trip's *actual* dates and
    // destination — an hourly forecast if the trip starts within 15
    // days, otherwise the same calendar dates one year ago as a stand-in
    // for a forecast that doesn't reach that far out yet. Only a trip
    // saved before this field existed has no weatherTags at all (not
    // even an empty array); for every other trip, this is the sole
    // source for these five flags.
    if (Array.isArray(tripData.weatherTags)) {
        hot   = tripData.weatherTags.includes('warm');
        cold  = tripData.weatherTags.includes('cold');
        snowy = tripData.weatherTags.includes('snow');
        rainy = tripData.weatherTags.includes('rain');
        windy = tripData.weatherTags.includes('wind');
        freezing = tripData.weatherTags.includes('freeze');
        bitterCold = tripData.weatherTags.includes('hardfreeze');
    }

    // Live weather override: notifications.js's checkWeatherChange() polls
    // the forecast for the current trip every so often while it's upcoming
    // and caches what it actually saw (hot/cold/snowy/rainy/windy) here.
    // This one stays additive/upgrade-only (never clears a flag the
    // real-forecast block above already set) — it exists to catch the
    // weather genuinely shifting after the trip was created, not to
    // second-guess the snapshot taken at creation time.
    if (tripData.id) {
        try {
            const live = JSON.parse(localStorage.getItem(`pm_wx_live_${tripData.id}`) || 'null');
            if (live) {
                if (live.hot)   hot   = true;
                if (live.cold)  cold  = true;
                if (live.snowy) snowy = true;
                if (live.rainy) rainy = true;
                if (live.windy || live.rainy) windy = true;
            }
        } catch (e) {}
    }

    // Activity flags (user chips + destination)
    const beach           = isBeachDest || sel.includes('Beach');
    const ski             = isSkiDest   || sel.includes('Snow Sports');
    const hiking          = sel.includes('Hiking');
    const camping         = sel.includes('Camping');
    const swimming        = beach || sel.includes('Swimming');
    const gym             = sel.includes('Gym');
    const business        = sel.includes('Business Trip');
    const nightOut        = sel.includes('Night Out');
    const baby            = sel.includes('Baby');
    const themePark       = sel.includes('Theme Park');
    const festival        = sel.includes('Festival');
    const roadTrip        = sel.includes('Road Trip');
    const citySightseeing = sel.includes('City Sightseeing');
    const dining          = sel.includes('Dining');
    const cruise          = sel.includes('Cruise');

    // Snow implies cold; cold does NOT imply snow. Stating the one true
    // direction here means Cold Weather items can each just test `cold`
    // instead of repeating `|| p.snowy`, and no item has to guess at the
    // forecast. The reverse implication is exactly the bug that put snow
    // boots and hand warmers on a 45-63°F rain-only Lisbon trip.
    /* Snow on the ground means hands-and-ears cold whatever the
       thermometer says, and it keeps every trip saved before the `freeze`
       tag existed behaving exactly as it did. */
    if (bitterCold) freezing = true;
    if (snowy)    freezing = true;
    /* Freezing implies cold; cold does not imply freezing. Stating the one
       true direction here lets Cold Weather items keep testing `cold`
       alone, and keeps the whole category honest - everything in it still
       only shows on a genuinely cold trip. */
    if (freezing) cold  = true;
    if (snowy)    cold  = true;

    // Activities can modify weather profile
    if (beach)    hot   = true;
    // Snow Sports is an activity, not a forecast: it implies cold-weather
    // gear, but must NOT fabricate `snowy` — that flag is reserved for
    // real snow in the forecast (otherwise a ski-themed Lisbon trip gets
    // Snowy Weather items with no snow anywhere in its forecast).
    if (ski)    { cold  = true; }

    // destinationCountry comes from the geocoding suggestion the user
    // picked in newTrip.html — null for trips saved before this was
    // tracked, or when a destination was typed without picking a
    // suggestion. Unknown defaults to international: suggesting Passport
    // when it isn't needed is a minor inconvenience, silently dropping it
    // from a real international trip is a much worse one.
    const isInternational = tripData.destinationCountry
        ? tripData.destinationCountry !== 'United States'
        : true;

    // Spring allergy (tree/grass pollen) season - trip's start date falls
    // in March through May. Month boundaries line up exactly with the
    // requested Mar 1 - May 31 range, so the existing month number is
    // enough without separate day-level checks.
    const springAllergy = month !== null && month >= 3 && month <= 5;

    return { hot, cold, freezing, bitterCold, snowy, rainy, windy, beach, ski, hiking, camping, swimming, gym, business, nightOut, baby, themePark, festival, roadTrip, citySightseeing, dining, cruise, isInternational, springAllergy, sarongDest };
}

/* Essentials and Electronics used to be undeletable: getSuggestedItemKeys
   ignored `dismissed` for them, so tapping the ✕ on a Passport or a Laptop
   stored the dismissal and then re-suggested the item anyway. The delete
   button was right there and simply didn't work, which reads as a bug
   rather than as a policy.

   Every category is deletable now. The set is kept because it still marks
   which categories are UNIVERSAL — suggested on every trip regardless of
   weather or activities — which is a different question from whether the
   user is allowed to remove one. */
const ALWAYS_SUGGEST_CATS = new Set(['Essentials', 'Electronics']);

function getItemKey(cat, name) { return `${cat}::${name}`; }

/* A trip shared between, say, a male and a female traveler must show
   BOTH of their gender-specific items on the one list they look at
   together - not whichever single person's own profile gender happens
   to be viewing it, and not an approximation. Plain 'nonbinary' looks
   like it should already cover this (every suggest() rule only ever
   excludes on g === 'male' or g !== <the other gender>) but isn't
   quite complete: Chain is gated with an exclusive g === 'male' check
   and no g !== 'female' counterpart, so nonbinary - which also fails
   that check - would silently drop it. Explicitly OR-ing both real genders instead
   covers every item regardless of how its own rule happens to be
   written, and getSuggestedItemKeys below treats this exact sentinel
   value as "do that union", so every caller sharing a trip's list
   just passes this instead of a real gender. */
/* ── Default quantities ──────────────────────────────────────────
   Quantity used to be traveler-count only, so a 2-person trip showed
   "x2 T-Shirts" whether it ran 4 nights or 14. Trip length is now an
   input: items tagged `per: 'day'` are worn once a day, `per: 'few'`
   are re-worn every few days, and everything else stays one per
   traveler (you don't need four coats). Daily wear is capped at a
   week because past that you're doing laundry, not packing 14 shirts.
   `shared: true` group gear stays at 1 regardless. */
const QTY_DAILY_CAP = 7;
const QTY_FEW_CAP    = 4;

function tripDays(tripData) {
    const from = tripData && tripData.fromDate ? new Date(tripData.fromDate) : null;
    const to   = tripData && tripData.toDate   ? new Date(tripData.toDate)   : null;
    if (!from || !to || isNaN(from) || isNaN(to)) return 1;
    const nights = Math.round((to - from) / 86400000);
    // A 4-night trip still needs 5 days of clothing.
    return Math.max(1, Math.min(60, nights + 1));
}

function defaultQtyFor(item, tripData) {
    if (item && item.shared) return 1;
    const travelers = Math.max(1, Math.min(100, parseInt(tripData && tripData.travelers) || 1));
    const days = tripDays(tripData);
    if (item && item.per === 'day') return travelers * Math.min(days, QTY_DAILY_CAP);
    if (item && item.per === 'few') return travelers * Math.min(Math.ceil(days / 3), QTY_FEW_CAP);
    return travelers;
}

/* ── AI hints ────────────────────────────────────────────────────
   The formula above is deliberately crude: it knows the trip length
   and headcount and nothing else - not the climate, not whether the
   hotel has laundry, not that a business trip needs a fresh shirt a
   day while a camping trip doesn't. /api/packing-hints asks a model
   to adjust specific quantities and returns them keyed by the same
   "Category::Name" string the rest of the list uses.

   These wrap defaultQtyFor rather than replacing it, so the formula
   stays the floor: no hints, a failed request, or an offline client
   all fall straight back to the deterministic answer. The hint only
   ever decides the *default* - once the user touches an item, their
   own itemState entry exists and wins permanently. */
function hintedQtyFor(item, tripData, cat, hints) {
    const h = hints && hints.qty && hints.qty[getItemKey(cat, item.name)];
    if (h && Number.isInteger(h.qty) && h.qty > 0) return h.qty;
    return defaultQtyFor(item, tripData);
}

/* The short "why" shown next to an adjusted quantity, or null. Server
   -sanitised, but still render it escaped - it is model output. */
function hintReasonFor(cat, name, hints) {
    const h = hints && hints.qty && hints.qty[getItemKey(cat, name)];
    return (h && h.why) || null;
}

/* Items the catalogue can't know about - a Type-F adapter for
   Portugal, shoulder covering for a temple visit. They live in their
   own category so they're visibly distinct from the 317 curated ones
   and can never collide with ALWAYS_SUGGEST_CATS.

   Deliberately not a human-readable name: it's a sentinel the clients
   translate at render time ("For Lisbon"), so it works in all seven
   languages without the server having to pick one. The leading
   underscores keep it out of ITEM_DB's keyspace for good. */
const AI_HINT_CATEGORY = '__ai__';


/* Shape version of a stored hints payload.
   Staleness used to be decided purely by inputs_hash — "were these hints
   generated from the trip as it is now". That misses the other way hints
   go out of date: the payload SHAPE changing. Adding the `maybe` bucket
   left every existing row without the key, with an inputs_hash that still
   matched perfectly, so nothing ever regenerated and the Just in case
   section had nothing to show on any trip that already had hints.
   Bump this whenever the payload gains or changes a field — and equally
   whenever the prompt changes what the payload is supposed to CONTAIN. A
   reworded prompt leaves the shape and the inputs_hash both untouched, so
   without a bump the new instruction only ever reaches brand-new trips and
   silently never reaches any trip that already has hints. (v3: thermal
   socks moved onto the Just in case shelf for cold trips, not just
   freezing ones. v4: Vest moved off the required list onto the shelf.
   v5: hand warmers offered when the forecast low is below 0C.
   v6: tripod and drone always on the shelf. v7: thermal socks gated on
   sub-zero rather than merely cold. v8: travel games on a train journey,
   and travelMode joins the inputs hash. v9: headlamp when camping.
   v10: laundry bag on trips longer than 8 days. v11: casual evening outfit
   for dining or a cruise, and the shelf cap raised to hold the floor.
   v12: the shelf targets at least 10 items and may propose its own.
   v13: beach mat when the beach is on the itinerary. v14: the shelf's
   conditions are enforced server-side, not merely asked for.) */
const HINTS_PAYLOAD_VERSION = 15;

/* True when a stored payload predates the current shape and should be
   regenerated even though the trip itself hasn't changed. */
function hintsPayloadOutdated(hints) {
    return !hints || (Number(hints.v) || 1) < HINTS_PAYLOAD_VERSION;
}

function hintAddedItems(hints) {
    return (hints && Array.isArray(hints.added)) ? hints.added : [];
}

function hintMaybeItems(hints) {
    return (hints && Array.isArray(hints.maybe)) ? hints.maybe : [];
}

/* Everything the hint request depends on. The stored hash is compared
   against this to decide whether hints went stale because the trip
   was edited - a time-based TTL would miss exactly that (it's the bug
   DestinationBriefService has, where changing trip dates leaves a
   24h-cached brief for the old ones in place). */
function hintsInputsHash(tripData) {
    const t = tripData || {};
    const parts = [
        (t.destination || '').toLowerCase().trim(),
        (t.destinationCountry || '').toLowerCase().trim(),
        t.fromDate || '', t.toDate || '',
        String(parseInt(t.travelers) || 1),
        (t.activityCategories || []).slice().sort().join(','),
        (t.weatherTags || []).slice().sort().join(','),
        (t.travelMode || '').toLowerCase().trim(),
    ].join('|');
    // djb2 - this only has to detect change, not resist collisions.
    let h = 5381;
    for (let i = 0; i < parts.length; i++) h = ((h * 33) ^ parts.charCodeAt(i)) >>> 0;
    return h.toString(36);
}

const SHARED_LIST_GENDER = '__shared_list__';
function itemSuggestedForSharedList(item, profile) {
    return item.suggest(profile, 'male') || item.suggest(profile, 'female');
}

// The canonical "what's on the packing list for this trip" computation —
// both packing-list.html and tripPreview.html's sidebar call this with
// their own trip profile/gender/dismissed-set/custom-items so they can
// never again independently drift on what counts as suggested.
function getSuggestedItemKeys({ profile, userGender, dismissed, customItems }) {
    const keys = [];
    const seenNames = new Set();
    Object.entries(ITEM_DB).forEach(([cat, items]) => {
        items.forEach(item => {
            /* Only the two binary genders get a filtered list: male sees
               the unisex items plus the male ones, female the unisex plus
               the female ones. Everything else - nonbinary, an unset
               gender, and the shared-trip sentinel - gets the union of
               both, so nothing gendered is hidden from someone who didn't
               pick one of the two.

               That union can't be left to the individual suggest() rules.
               Most male items are written `g !== 'female'`, which nonbinary
               already passes, but Accessories::Chain is gated on an
               exclusive `g === 'male'` with no counterpart - so nonbinary
               silently lost exactly that one item while getting every
               other male one. Deciding it here instead of inside ~300 rules
               means the guarantee holds however any single rule is worded. */
            const included = (userGender === 'male' || userGender === 'female')
                ? item.suggest(profile, userGender)
                : itemSuggestedForSharedList(item, profile);
            if (!included) return;
            if (dismissed.has(getItemKey(cat, item.name))) return;
            const normName = item.name.toLowerCase().trim();
            if (seenNames.has(normName)) return;
            seenNames.add(normName);
            keys.push(getItemKey(cat, item.name));
        });
    });
    Object.entries(customItems || {}).forEach(([cat, names]) => {
        names.forEach(name => keys.push(getItemKey(cat, name)));
    });
    return keys;
}

/* ═══════════════════════════════════════════════════════════════
   Node export. This file is loaded as a plain browser <script> by
   packing-list.html and tripPreview.html, which is why everything
   above is a bare top-level declaration rather than a module - that
   must not change. The guard below is inert in a browser (no
   `module`) and lets api/packing-hints.js require() the very same
   ITEM_DB and rules the two clients run, so the server can compute
   the base list itself instead of trusting a client to send it.
   ═══════════════════════════════════════════════════════════════ */
if (typeof module !== 'undefined' && module.exports) {
    module.exports = {
        ITEM_DB, ALWAYS_SUGGEST_CATS, SHARED_LIST_GENDER,
        getItemKey, buildTripProfile, getSuggestedItemKeys,
        tripDays, defaultQtyFor, hintedQtyFor, hintReasonFor,
        hintAddedItems, hintMaybeItems, hintsInputsHash,
        HINTS_PAYLOAD_VERSION, hintsPayloadOutdated,
        AI_HINT_CATEGORY,
        QTY_DAILY_CAP, QTY_FEW_CAP,
    };
}
