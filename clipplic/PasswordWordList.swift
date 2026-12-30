//
//  PasswordWordList.swift
//  clipplic
//

import Foundation

/// Short, common words for word-style passwords. No duplicates: strength is worked out from the count.
enum PasswordWordList {
    static let words: [String] = """
        acorn actor adobe agent alarm album alley almond amber anchor angle ankle apple apron arch arena
        armor arrow artist aspen atlas attic autumn avocado axis badge bagel baker bakery balcony ball
        bamboo banana band banjo bank banner barn barrel basil basin basket bath beach bead beam bean bear
        beaver beetle bell belt bench berry bike birch bird biscuit bison blanket blaze blender block
        blossom blouse board boat bolt bonfire book boot border bottle boulder bowl bracelet braid branch
        brass bread breeze brick bridge brook broom brush bubble bucket buckle buffalo builder bulb bumper
        bunny burger butter button cabbage cabin cable cactus cake calendar camel camera camp canal candle
        candy canoe canvas canyon cape captain caramel caravan card cargo carpet carrot cart castle cave
        cedar celery cello cement cereal chain chair chalk channel chapel charm chart cheese cherry chess
        chest chicken chimney chin chip choir cider cinema circle circus citrus city clam clarinet clay
        cliff clock cloth cloud clover coach coast coat cobra cocoa coconut coffee coin collar comet compass
        cookie copper coral cork corn corner cottage cotton couch cousin cover coyote crab cradle crane
        crater crayon cream creek crest cricket crow crown crumb crystal cube curtain cushion cycle cymbal
        dagger daisy dance dawn deck deer delta denim desert desk dial diamond diary dice diesel dinner
        dinosaur dish dock doctor doll dolphin domino donkey donut door dough dove dragon drawer dream dress
        drift drill drum duck dune dust eagle earth easel echo eclipse edge elbow elephant elevator ember
        emerald engine envelope evening fabric falcon family farm farmer feast feather fence fern ferry
        festival fiddle field film finch finger fire fish flag flame flamingo flask fleet flint flood floor
        flour flower flute folder forest fork fossil fountain frame freckle freezer frog frost fruit funnel
        galaxy gallery garage garden garlic garnet gate gazelle gecko geyser giant ginger giraffe glacier
        glass globe glove glue goat gold goose gorilla grain granite grape graph grass gravel gravy grid
        grill grove guitar gull gust habit hail hallway hammer hammock hamster handle harbor harp harvest
        hawk hazel heart hedge helmet herb hero heron hill hinge hive hockey honey hood hoof hook horizon
        horn horse hotel hour house hummus hunter husky icicle igloo iguana island ivory jacket jade jaguar
        jasmine jazz jeans jelly jewel jigsaw journal journey judge juice jungle juniper jury kale kangaroo
        kayak kebab kernel ketchup kettle kiosk kitchen kite kitten kiwi knee knight knot koala label ladder
        ladle lady lagoon lake lamb lamp lantern laptop lark laser latch lava lavender lawn leaf leather
        ledge lemon lens leopard letter lettuce library lilac lily lime linen lion lizard llama lobster
        locker locket lodge lotus lumber lunch lynx machine magnet magpie mango maple marble march margin
        marina market marsh mask meadow medal melody melon memory mermaid metal meteor milk mill mineral
        mint mirror mitten model molar monkey month moon moose morning mosaic moss moth motor mountain mouse
        movie muffin mural muscle museum mushroom music mustard nail napkin narrow navy nebula neck necklace
        needle neon nest nickel night noodle north nose notebook novel nugget nurse nutmeg oasis ocean
        octopus office olive onion opal opera orange orbit orchard orchid organ origami osprey ostrich otter
        oven oxygen oyster paddle page paint palace palm pancake panda panel panther papaya paper parade
        park parrot parsley party pasta pastry path patio peach peacock peanut pear pearl pebble pecan pedal
        pelican pencil penguin pepper perch perfume petal phone photo piano pickle picnic pier pigeon pillow
        pilot pine pioneer pirate pizza planet plant plate plaza plum pocket poem poet polar pond pony
        popcorn poppy porch portal poster potato pottery powder prairie pretzel prince printer prism prize
        puddle puffin pulley pump pumpkin puppet puppy purse puzzle pyramid python quail quarry quartz queen
        quest quilt quiver rabbit raccoon radar radio radish raft rail rain raisin ramp ranch ranger raven
        ravine razor reef relic ribbon rice ridge ring river road robin robot rocket rodeo roof room rooster
        root rope rose rotor route rowboat ruby rudder ruler runner saddle safari saffron sage sail sailor
        salad salmon salt sand sandal satin sauce sauna scarf school scooter scout screen screw sculptor
        seal season seed sesame shadow shark shed sheep shelf shell shelter shield ship shirt shoe shore
        shovel shower shrimp signal silk silver singer siren skate sketch skirt sled sleet sloth smile smoke
        snack snail snake snow soap soccer sock sofa soil solar soldier song sonnet soup spark sparrow
        spatula spice spider spinach spiral sponge spoon spring spruce square squash squid squirrel stable
        stadium stage stair stamp star statue steam steel stem stereo stone stool storm story stove straw
        stream street string studio subway sugar suitcase summer summit sunset surf swallow swan sweater
        swing sword syrup table tablet taco tail tailor tango tape target tart taxi teacher teapot temple
        tennis tent terrace theater thimble thistle thread throne thumb thunder ticket tide tiger tile
        timber toast tofu tomato tool topaz torch tornado tortoise totem toucan towel tower town tractor
        trail train tram travel tray treasure tree trellis tribe tricycle trophy trout truck trumpet trunk
        tulip tuna tundra tunnel turban turbine turkey turnip turtle tuxedo twig twilight umbrella uncle
        unicorn uniform universe urchin vacuum valley valve vanilla vase vault vector velvet vendor vest
        village vine vinegar vineyard violet violin visitor volcano volume voyage waffle wagon waiter wallet
        walnut walrus waltz water wave weasel weaver wedge weekend whale wheat wheel whisker whistle willow
        wind window wing winter wizard wolf wombat wood wool world wreath wren writer yacht yard yarn yogurt
        zebra zenith zephyr zero zigzag zinc zipper zone zucchini
        """.split(whereSeparator: \.isWhitespace).map(String.init)
}
