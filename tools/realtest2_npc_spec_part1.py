"""Realtest2 NPC content spec, part 1 (NPCs 1-10).

Each NPC: identity, scene spec, and full dialogue trees. Trees are lists of
(node_id, speaker, text, choices, terminal); choices route to node ids.
Voices are individually written; cross-references build one living map.
"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from realtest2_npc_emitters import (
    NPC_ART_EXTENSIONS, write_dialogue, write_talk_profile,
    write_auto_profile, write_npc_scene,
)

SPEAKERS = {"npc": "npc", "player": "player"}


def T(npc_id, key, nodes):
    return write_dialogue(npc_id, key, SPEAKERS, nodes)


# ============================================================ 1. SER GARRICK
garrick_dialog = {
    "casual": [
        ("entry", "npc", "Halt! ...Oh. You again, recruit. At ease. These old knees lock up if I stand too straight.",
         [("ask_knees", "Ask about his knees.", "knees"),
          ("ask_stories", "Ask for a war story.", "stories")], False),
        ("knees", "npc", "Seventeen sieges, four cart accidents, one very persuasive goat. Knees keep a ledger, recruit. Mine is overdrawn.",
         [("ledger", "Ask about the goat.", "goat")], False),
        ("goat", "npc", "Castle Rowan, year of the hail. A goat ate the siege plans. Both copies. We improvised with a tablecloth. Won anyway. The goat got a medal before I did.", None, True),
        ("stories", "npc", "Pick a siege. The Wet One, the Long One, or the one where we besieged a barn by accident.",
         [("wet", "The Wet One.", "wet"), ("barn", "The barn one.", "barn")], False),
        ("wet", "npc", "Three weeks of rain. Both armies drowned in mud up to the shields. We won because our boots were worse and let us grip. Never trust good boots in a siege, recruit.", None, True),
        ("barn", "npc", "Scout reported 'fortified structure, unknown garrison.' Turned out to be a barn. Forty armed men saluted a very confused cow. We still sing the song. You don't get the verses.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "...Hmph. Flattery. The recruits who flattered me died at honorable rates, same as the honest ones. But say it again, I wasn't listening.",
         [("again", "Repeat the compliment, louder.", "again")], False),
        ("again", "npc", "Better. Slightly. Promotion to Senior Recruit, effective immediately. Responsibilities include existing and staying out of ditches.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Ha! I have armor older than you, and the armor fared better. ...That was almost a compliment to you. Don't push it, recruit.",
         [("push", "Push it anyway.", "push"),
          ("retreat", "Salute and retreat.", "retreat")], False),
        ("push", "npc", "Bold. Wrong century, but bold. My late wife would have liked you. She also never listened to a word I said. It kept us both alive.", None, True),
        ("retreat", "npc", "Smart. The smart ones lived. Dismissed, Senior Recruit. ...The visor stays down for a reason, you know.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Insults! By the gods, finally someone honest. Everyone out here tiptoes. Say it louder and stand by it—",
         [("louder", "Say it louder.", "louder"),
          ("apologize", "Apologize quickly.", "apologize")], False),
        ("louder", "npc", "THAT'S THE SPIRIT! Wrong, but spirited. Report to the training dummy east of the houses and take it out on the wood, not the veterans.", None, True),
        ("apologize", "npc", "Never apologize for meaning it, recruit. Apologize for getting caught. That was a joke. Mostly. Fall out.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Patrol gossip is the only reliable intelligence in this place. Item one: that yeti's ice cream is actually good. Item two: someone keeps sweeping the east road at night. Bones don't sweep themselves. Usually.",
         [("bones", "Ask about the bones.", "bones"),
          ("more", "Ask for item three.", "more")], False),
        ("bones", "npc", "Friendly skeleton. Name of Grim. Sweeps, hums, complains about leaves. I fought skeletons. Those were worse. Standards, recruit.", None, True),
        ("more", "npc", "Item three: Isolde, the sword girl by the far ridge, is at ninety-nine wins. She's pacing like the count matters. It does. To her. Be careful or be number one hundred.", None, True),
    ],
}
garrick_auto1 = [
    ("entry", "npc", "...knees, remember the knees... twenty laps in my day. Now I count the laps of the village. It's one lap. It's a small village.", None, True),
]
garrick_auto2 = [
    ("entry", "npc", "Sword's clean. Boots are clean. Helmet's... where's my— no. There it is. On my head. Good soldier, that helmet. Never wanders.", None, True),
]
garrick_spec = {
    "id": "garrick", "name": "Ser Garrick", "collision": (14, 76), "walk_speed": 85,
    "patrol": 150, "cell_w": 96, "cell_h": 83,
    "rows": {"idle": 1, "walk": 7, "fight": 8}, "walk_fps": 7, "idle_fps": 1, "fight_fps": 10,
    "traits": {"sociability": 0.15, "diligence": 0.8, "risk_tolerance": 0.4},
    "stats": {"trust": 70.0, "favor": 65.0, "anger": 8.0, "talk_need": 15.0},
}

# ============================================================ 2. YOLANDA
yolanda_dialog = {
    "casual": [
        ("entry", "npc", "Oh! Hello, small warm one. Yolanda is selling ice cream today. Glacier cones. Very cold. Very... melty, lately.",
         [("buy", "Ask what's in a glacier cone.", "buy"),
          ("melt", "Ask about the melting.", "melt")], False),
        ("buy", "npc", "Snow from the high peaks, cream from a very brave goat, and one berry. The berry is a secret. The goat is also somewhat of a secret.",
         [("brave", "Why is the goat brave?", "brave")], False),
        ("brave", "npc", "The goat climbs to the peaks WITH Yolanda. No ropes. No fear. Yolanda has asked the goat to teach her. The goat has declined.", None, True),
        ("melt", "npc", "Yolanda has a system. Morning: sell to the west walkers. Noon: stand in the shadow of the big wall. Evening: what melts, becomes 'flavored snow'. Nothing is wasted.",
         [("flavored", "Buy a flavored snow.", "flavored")], False),
        ("flavored", "npc", "Wise choice! Same price, more soup. ...Yolanda is still working on the sales words.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "...Yolanda's fur is fluffiest in winter, yes. You have good eyes for fluff. Take one extra scoop. You earned it with honesty.",
         [("fluff", "Thank her.", "fluff")], False),
        ("fluff", "npc", "There is also a winter compliment discount. Come back when your nose is red. Yolanda remembers her regulars.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Ohh. Ohh no. Small warm one. Yolanda is four hundred winters old and once sat on a suitor. By accident. The courtship ended in the spring thaw. It was beautiful and terrible.",
         [("sit", "Ask about the suitor.", "sit"),
          ("persist", "Remain undeterred.", "persist")], False),
        ("sit", "npc", "He said 'I feel like you're not hearing me.' Yolanda WAS not hearing him. She was sitting on him. We laugh now. Alone. Separately.", None, True),
        ("persist", "npc", "Persistence! Like an avalanche. ...Fine. One compliment-free cone, on the house. This is not a date. It is customer relations.", None, True),
    ],
    "insult": [
        ("entry", "npc", "...Yolanda will remember this. Not with anger. With a smaller scoop. The scoop of remembrance.",
         [("apology", "Apologize and buy two cones.", "apology")], False),
        ("apology", "npc", "Apology accepted. Scoop restored. The second cone is for the road. Or the wall shadow. Wherever the day melts slowest for you.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Gossip! Yolanda collects it like snowballs. Slightly melted, oddly shaped. The little green one, Bumble, tasted Yolanda's cart yesterday. Said it was 'sturdy, nine out of ten.'",
         [("bumble", "Ask about Bumble.", "bumble"),
          ("hot", "Ask if anyone gossips about YOU.", "hot")], False),
        ("bumble", "npc", "A slime who wants to be a chef. Ambition in a gelatin body. Yolanda respects it. Do not let him near the cream. For... culinary reasons.", None, True),
        ("hot", "npc", "The witch, Fenwick, says Yolanda's cart blocks the 'wind currents of the west road.' Fenwick also says rain is coming every day. It is not. It is never. We live in fear of no rain, together.", None, True),
    ],
}
yolanda_auto1 = [
    ("entry", "npc", "Berry count... fourteen. Cone count... forty. Goat patience... low, after morning climb. Business is good.", None, True),
]
yolanda_auto2 = [
    ("entry", "npc", "Sun is moving. Yolanda is not moving fast enough. Story of the last four hundred years, really.", None, True),
]
yolanda_spec = {
    "id": "yolanda", "name": "Yolanda", "collision": (26, 108), "walk_speed": 70,
    "patrol": 120, "cell_w": 106, "cell_h": 122,
    "rows": {"idle": 2, "walk": 6}, "walk_fps": 6, "idle_fps": 2,
    "traits": {"sociability": 0.7, "diligence": 0.5, "risk_tolerance": -0.2},
    "stats": {"trust": 80.0, "favor": 78.0, "talk_need": 30.0, "energy": 70.0},
}

# ============================================================ 3. BUMBLE
bumble_dialog = {
    "casual": [
        ("entry", "npc", "Oh!! A person! Hello hello! Bumble is practicing flavor profiles today! Current assignment: this rock. Verdict so far: mineral-forward, with a lengthy finish!",
         [("rock", "Ask how the rock tastes.", "rock"),
          ("chef", "Ask about the chef dream.", "chef")], False),
        ("rock", "npc", "Complex! The outside is all dust and ambition, but the INSIDE— the inside is still rock. Bumble is learning that some things are the whole way down.",
         [("bag", "Offer your bag for tasting.", "bag")], False),
        ("bag", "npc", "!!! ...Leather, six out of ten, needs salt. Rope fibers, four, chewy in a fun way. A crust of bread— NINE. NINE OUT OF TEN. Bumble will remember this bread forever. Bumble has already eaten it. Sorry. Speed is Bumble's only skill.",
         [("forgive", "Forgive Bumble. Slowly.", "forgive")], False),
        ("forgive", "npc", "You are kind! Bumble's mentor once said a chef must taste everything but steal nothing. Bumble is... half a chef.", None, True),
        ("chef", "npc", "A REAL chef! With a kitchen, and a fire Bumble is not allowed near, and customers who come back on purpose! Slimes can't hold knives. Bumble has considered spoons. Spoons are optimistic.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "You think Bumble has good taste?! Bumble HAS good taste! It's the only kind! ...That was a joke about being a slime. Bumble has been working on it. Did it land? Please say it landed.",
         [("landed", "Tell Bumble it landed.", "landed")], False),
        ("landed", "npc", "BEST DAY. Bumble is writing it down on the list of good days. The list is short. Today goes at the top!", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Fl-flirt?! With Bumble?! Warning: Bumble absorbs everything Bumble hugs. Past suitors are... fine. Probably fine. Somewhere in here. It's why Bumble hugs CONES now.",
         [("cone", "Accept a cone hug instead.", "cone")], False),
        ("cone", "npc", "Cone hug! Safest hug on the market! Slight stickiness, zero absorption, all the warmth Bumble can filter. Cherish it.", None, True),
    ],
    "insult": [
        ("entry", "npc", "...Oh. That's... that's going straight into the middle. Bumble doesn't have skin, so words just... settle. Like sugar in tea. Bumble will think about this at 3am, which is when slimes think.",
         [("sorry", "Take it back fast.", "sorry")], False),
        ("sorry", "npc", "Retracted! Dissolved! ...The middle is still sugared but the top is calm again. Bumble bounces. It's the one thing slimes always do.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Gossip is just flavor without the calories! Bumble heard the flower lady, Poppy, is matchmaking. She put a red flower ON Yolanda's cart as a 'signal.' Nobody knows for whom!",
         [("signal", "Ask who the signal is for.", "signal"),
          ("taste", "Ask what gossip tastes like.", "taste")], False),
        ("signal", "npc", "Bumble investigated! It is for the mapmaker, Corvin. He walked past, measured the flower, and wrote 'unexplained flora' in his notebook. Poppy nearly exploded.", None, True),
        ("taste", "npc", "Sweet at the start, bitter if it's about you, and if it's REALLY good it leaves an aftertaste for days. Ten out of ten. No nutritional value. Bumble's favorite food group.", None, True),
    ],
}
bumble_auto1 = [
    ("entry", "npc", "Tasting notes... grass: green. Mud: earthy, surprise nuts. That bug: MOVING, not recommended, zero stars, would taste again.", None, True),
]
bumble_auto2 = [
    ("entry", "npc", "Spoon technology update: Bumble held one for eleven seconds today. Progress is slow and Bumble is very proud.", None, True),
]
bumble_spec = {
    "id": "bumble", "name": "Bumble", "collision": (18, 40), "walk_speed": 130,
    "patrol": 260, "cell_w": 96, "cell_h": 96,
    "rows": {"idle": 4, "walk": 4}, "walk_fps": 6, "idle_fps": 3,
    "traits": {"sociability": 0.9, "diligence": 0.3, "risk_tolerance": 0.1},
    "stats": {"trust": 75.0, "favor": 80.0, "talk_need": 45.0, "curiosity": 60.0},
}

# ============================================================ 4. GRIM
grim_dialog = {
    "casual": [
        ("entry", "npc", "Mind the pile. That's today's leaf collection. Same leaf, actually. It keeps coming back. I've named it Relapse.",
         [("leaf", "Ask about Relapse.", "leaf"),
          ("work", "Ask why a skeleton sweeps.", "work")], False),
        ("leaf", "npc", "Every morning, I sweep it to the west. Every evening, the wind returns it to the east. It's the only conversation I win all day, and even that's a draw.",
         [("wind", "Offer to help sweep.", "wind")], False),
        ("wind", "npc", "Generous. Futile, but generous. You sweep west, I'll sweep east, and Relapse will split the difference. That's teamwork. That's all teamwork ever was.", None, True),
        ("work", "npc", "Two hundred years of habits don't die with you. I swept the barracks. Now I sweep the road. The road has better gossip and worse pay.",
         [("barracks", "Ask about the barracks.", "barracks")], False),
        ("barracks", "npc", "Cold floors, warm bread, loud men. I was the loud one, if you can believe it. Lungs like bellows. ...I miss the bellows part most, honestly.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "A compliment. For the sweeping. You know what, I'll take it. It's not 'good hustle' or 'nice boots, skeleton.' Those were actual barracks compliments. I was there.",
         [("boots", "Compliment his boots.", "boots")], False),
        ("boots", "npc", "These boots have outlasted the feet that bought them. That's not loyalty, that's irony. ...But my posture improved just now, so thank you.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "I'm flattered. And bone-dry, in every possible sense. Also, you'd be courting a widower twice over— once by death, once by my wife moving to the coast with 'the good chair.'",
         [("chair", "Ask about the chair.", "chair")], False),
        ("chair", "npc", "The ONE thing we never fought about was that chair. Then I died, and she took it within the fortnight. Love persists. Furniture relocates.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Sticks and stones may break my bones— and did, extensively, mostly the left femur— but words need living tissue to hurt. You're firing blanks at a dead man.",
         [("femur", "Ask about the femur.", "femur")], False),
        ("femur", "npc", "Ladder. Third rung. Brewery. The rung wasn't rotten— my footing was. Don't drink and climb, recruit. Ser Garrick says it better, but I say it deader.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Skeletons hear things. Mostly the ground. Footsteps at night, east ridge: one set, heavy, armored. That's your knight-in-full-plate, Marlow. Sleeps standing up. I've checked. Twice.",
         [("checked", "Ask why he checked.", "checked"),
          ("more", "Ask what else the ground says.", "more")], False),
        ("checked", "npc", "Professional curiosity. I was a barracks man. Someone standing asleep in full plate is either cursed, devoted, or hiding their face from an old song. All three are good stories.", None, True),
        ("more", "npc", "The ground says the duelist, Isolde, practices her hundredth win speech before breakfast. To a scarecrow. The scarecrow has lost ninety-nine times. It takes it well.", None, True),
    ],
}
grim_auto1 = [
    ("entry", "npc", "Sweep... sweep... west with you, Relapse. We both know how this ends. Same as yesterday. Endure anyway. It's the whole job.", None, True),
]
grim_auto2 = [
    ("entry", "npc", "Hm hm hm... what is that tune... ah. The barracks bread song. Two hundred years and the chorus is still just 'bread, bread, bread.' Timeless.", None, True),
]
grim_spec = {
    "id": "grim", "name": "Grim", "collision": (14, 92), "walk_speed": 75,
    "patrol": 130, "cell_w": 122, "cell_h": 100,
    "rows": {"idle": 2, "walk": 4}, "walk_fps": 6, "idle_fps": 2,
    "traits": {"sociability": 0.3, "diligence": 0.9, "risk_tolerance": 0.5},
    "stats": {"trust": 72.0, "favor": 68.0, "sadness": 12.0, "talk_need": 20.0},
}

# ============================================================ 5. ROSA
rosa_dialog = {
    "casual": [
        ("entry", "npc", "Sit, sit— no? Fine, stand with your ears. I'm mid-weave and this basket has OPINIONS. Reed goes over, under, over... there. Now. Talk to me. I've been alone with a basket for an hour.",
         [("basket", "Ask about the baskets.", "basket"),
          ("news", "Ask for the local news.", "news")], False),
        ("basket", "npc", "Double-woven bottoms, triple for the market ones. A Rosa basket holds water for a full morning. Not that you'd carry water in it. But you COULD. That's craftsmanship you can trust with soup.",
         [("learn", "Ask if she'd teach weaving.", "learn")], False),
        ("learn", "npc", "Tuesdays. Bring your own reeds and your own patience. I teach the way I learned: you ruin three baskets, then your hands understand, then you stop ruining baskets and start ruining Tuesday evenings instead.", None, True),
        ("news", "npc", "Local news! The mapmaker measured the flower lady's flower. The flower lady measured the mapmaker right back— with her EYES. The toy, Wobbles, wound itself too tight Tuesday and vibrated into a ditch. The ditch was fine. And the witch says rain. The witch always says rain.",
         [("witch", "Ask about the witch.", "witch")], False),
        ("witch", "npc", "Fenwick. Sweet as spring rain, which is also what she forecasts, constantly, wrongly. Between us: her weather is wrong but her tea is exactly right. Curious, no?", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Flattery! Correct choice! Compliment the baskets, though— the hair has heard it all. ...Fine, it's a good hair day. The humidity agrees with it, which the humidity does for no one else in this village.",
         [("baskets2", "Compliment the baskets.", "baskets2")], False),
        ("baskets2", "npc", "NOW we're talking. That one there is the finest in the row. Triple-bottom. You could carry a small angry cat in it. I'll knock the price down to 'compliment price' which is real money, mind.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Ohh, we're doing THIS? Listen— I'm forty, my knees weave better than my future, and every romance in this village ends with someone moving to the coast. But go on. It's good for the weave. I'll pretend to be unbothered.",
         [("coast", "Ask about the coast.", "coast")], False),
        ("coast", "npc", "The coast is where this village sends its heartbreak. There's basically a ferry schedule. You seem nice. Stay off the ferry schedule.", None, True),
    ],
    "insult": [
        ("entry", "npc", "I'm sorry, an insult? From YOU? Sweetheart, I have been insulted by professionals. A colonel's wife once called my baskets 'rustic' with her WHOLE chest. You'll have to practice. Come back Thursday.",
         [("thursday", "Come back Thursday.", "thursday")], False),
        ("thursday", "npc", "I'll have the reeds out and expectations low. That's the Rosa guarantee: second chances, first-rate baskets, zero secrets kept on your behalf.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "You came to the source. Everything east of the houses heard it from me, and everything west heard it from the houses. Care to trade? I'll start: the healer, Doe, charges one STORY per cure. And she keeps them all. In a book. With an index.",
         [("book", "Ask about the book.", "book"),
          ("trade", "Trade a story of your own.", "trade")], False),
        ("book", "npc", "Leather-bound. Tiny lock. She let me see the INDEX once. Under 'B' someone is filed as 'brave, stupid, or both.' I'm not saying who. I'm saying bring a good story if you ever get sick.", None, True),
        ("trade", "npc", "A player who walks INTO danger and walks back out? File that under 'B.' And... thank you. That one goes in MY book, the one without a lock. Best trade all week.", None, True),
    ],
}
rosa_auto1 = [
    ("entry", "npc", "Over, under, over, under... the reeds know the pattern better than my hands do. Good. One of us should.", None, True),
]
rosa_auto2 = [
    ("entry", "npc", "Rumor check: west road, yeti cart, flower on the counter. Confirmed. Just who the flower is FOR remains unconfirmed. Stay tuned. I mean it. Stay. Tuned.", None, True),
]
rosa_spec = {
    "id": "rosa", "name": "Rosa", "collision": (14, 108), "walk_speed": 95,
    "patrol": 180, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 5}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.85, "diligence": 0.7, "risk_tolerance": 0.2},
    "stats": {"trust": 65.0, "favor": 70.0, "talk_need": 50.0, "curiosity": 55.0},
}

# ============================================================ 6. FENWICK
fenwick_dialog = {
    "casual": [
        ("entry", "npc", "Oh! Hello! Sorry— one moment— is that cloud... no. No, that's a bird. Probably a bird. Sorry. It's just, if it were a cloud, and it were THAT cloud, then— sorry. Hello. I'm Fenwick. It might rain.",
         [("rain", "Ask if it's actually going to rain.", "rain"),
          ("cloud", "Ask about the cloud.", "cloud")], False),
        ("rain", "npc", "The signs say yes. The barometer says no. The tea leaves said 'Tuesday,' which isn't even a weather. My grandmother could read the sky like a menu. I got the anxiety and the hat, but not the gift.",
         [("hat", "Ask about the hat.", "hat")], False),
        ("hat", "npc", "Grandmother's. Weather-witch tradition: the taller the hat, the better the forecast. Hers was enormous. Never wrong. Mine is... a modest height. Frankly it overpromises.", None, True),
        ("cloud", "npc", "Which— the one shaped like regret? Or the one shaped like a very specific sheep I failed to save from a creek in my youth? Because one of those is a cloud and one is a memory and I mix them up when I'm tired.",
         [("sheep", "Ask about the sheep.", "sheep")], False),
        ("sheep", "npc", "Her name was Marigold. She was FINE. She got out of the creek on her own while I panicked. The sheep have never let me forget it. Their eyes... they remember.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "You— really? Me? Oh no. Now I have to live up to it. What if I'm not as nice as you think and it rains on something you love and— okay. Okay. Breathing. Thank you. I will try to deserve it, weather permitting.",
         [("deserve", "Assure Fenwick of her worth.", "deserve")], False),
        ("deserve", "npc", "That's... the sky feels a little steadier, actually. Maybe that's the trick— maybe confidence IS the forecast. Don't tell the other witches. There are no other witches. Tell no one.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Fl-flirting? With the weather girl? Okay okay okay— my hands are full of umbrella, my hat is at a whimsical angle, and there's a sixty percent chance I misheard. Say it once more, slowly, so the panic can take notes.",
         [("repeat", "Repeat it, calmly.", "repeat")], False),
        ("repeat", "npc", "...Clear skies. Actually clear skies. First accurate forecast in a decade, and it's about YOU. Grandmother would be proud. I need to sit down. On the umbrella. It's fine. Everything's fine.", None, True),
    ],
    "insult": [
        ("entry", "npc", "You're right. You're probably right. The forecasts ARE wrong. Marigold WOULD judge me. I should just— should I take the hat off? Is that what this is? The hat comes off and the—",
         [("hat_on", "Tell her to keep the hat ON.", "hat_on")], False),
        ("hat_on", "npc", "...Keep it? The hat stays. forecasts will be wrong but the hat will be TALL. That's the deal my grandmother made with the sky and I'm not breaking it on a bad Tuesday.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Oh I don't gossip, I just— track atmospheric conditions of a SOCIAL nature, so: the humidity near the cactus is hostile, there's a front of awkward wherever Poppy and Corvin are both standing, and Isolde's victory pressure is at record highs. Ninety-nine and holding.",
         [("pressure", "Ask about Isolde's pressure.", "pressure")], False),
        ("pressure", "npc", "Every morning: 'today's the day.' Every evening: ninety-nine. She won't duel the scarecrow for the hundredth— too easy, doesn't count, she says. She needs someone REAL. ...I did not just say that. Forget the atmosphere said anything.", None, True),
    ],
}
fenwick_auto1 = [
    ("entry", "npc", "Checking the sky... cumulus, humilis, benign... or is it mediocris. Ugh, Fenwick, it's one or the other, commit— mediocris! Written down! Witnessed by a bird!", None, True),
]
fenwick_auto2 = [
    ("entry", "npc", "If the wind shifts tonight the ice cream cart stays in the wall shadow. If it doesn't shift, the cart should ALSO be in the wall shadow. The wall shadow is load-bearing in all my forecasts.", None, True),
]
fenwick_spec = {
    "id": "fenwick", "name": "Fenwick", "collision": (14, 112), "walk_speed": 100,
    "patrol": 200, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 4, "fight": 3}, "walk_fps": 7, "idle_fps": 1, "fight_fps": 8,
    "traits": {"sociability": 0.6, "diligence": 0.5, "risk_tolerance": -0.6},
    "stats": {"trust": 70.0, "favor": 72.0, "sadness": 10.0, "suspicion": 5.0},
}

# ============================================================ 7. CACTUS PETE
pete_dialog = {
    "casual": [
        ("entry", "npc", "Humid. It's humid again. You know what the desert has? DIGNITY. Dry, prickly dignity. You know what this place has? Moss. On me. Personally.",
         [("desert", "Ask about the desert.", "desert"),
          ("moss", "Offer to help with the moss.", "moss")], False),
        ("desert", "npc", "Sandstone sunsets. Coyote choirs. Water so scarce it became a legend— and I miss the LEGEND more than the water. You can't miss water here. It just FALLS ON YOU. Uninvited.",
         [("legend", "Ask about the legend.", "legend")], False),
        ("legend", "npc", "The Hidden Spring of the Red Mesa. Never found it. Forty years of searching. My cousin says it's a metaphor. My cousin is a succulent and has no wisdom.", None, True),
        ("moss", "npc", "Careful— CAREFUL. The needle zones are marked by which bits of me grimace. You'd be the first to try. The birds tried once. We don't discuss the birds.",
         [("birds", "Ask about the birds.", "birds")], False),
        ("birds", "npc", "A robin. Nested IN my arm. Called it 'cozy.' I was a home before I was a person. The eggs hatched. The fledglings imprint on me every spring. I am a legend to THEM, and it's exhausting.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "...Say that again. Slower. About the needles. Are they MAJESTIC? Structurally intimidating? I've been called 'hazardous' and 'a lawsuit' but never majestic.",
         [("majestic", "Confirm: majestic.", "majestic")], False),
        ("majestic", "npc", "Majestic. MAJESTIC. The desert doesn't lie and neither do you. You may stand within four feet of me. That's the inner circle. Mind the grimace zones.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Nope. Nope! I know where this goes. You get close, you get stuck, we fall in love, one of us gets repotted— I've seen it. The romance novels at the market stand? I'm IN one. Page forty. 'Prickly exterior, guarded heart.' I'm suing.",
         [("sue", "Ask about the lawsuit.", "sue")], False),
        ("sue", "npc", "The author is a hedge. Claims it's 'inspired by a mutual friend.' We settle out of court for one rainy-season umbrella. The case is ongoing. My heart remains unguarded and EXTREMELY thorned.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Heh. HEH. You wanna compare skin problems? You wanna go? I photosynthesize out of SPITE, kid. Spite and sunlight. Say it again and I'll be your most immovable problem.",
         [("apologize2", "Back away slowly.", "apologize2")], False),
        ("apologize2", "npc", "Smart. The needles relax when I laugh, which is a design flaw the desert never fixed. ...You're alright. Humid, but alright.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Gossip takes root anywhere, even here. Item one: that toy— Wobbles— found a button collection in the west ditch and now considers itself WEALTHY. Item two: nobody asks the cactus for gossip. Their loss. Roots hear EVERYTHING.",
         [("buttons", "Ask about the buttons.", "buttons"),
          ("roots", "Ask what the roots hear.", "roots")], False),
        ("buttons", "npc", "Seventeen buttons, one bootlace, and a spoon that may or may not be Bumble's. The toy trades buttons for winding time. There's an entire button economy and it's more stable than anything the humans run.", None, True),
        ("roots", "npc", "Footsteps. Sleepless knights standing all night. Minotaur hooves, gentle ones, gathering herbs at dawn— don't tell her I know. Roots don't lie, but they also don't publish. Mostly.", None, True),
    ],
}
pete_auto1 = [
    ("entry", "npc", "Day four hundred and... something of the humidity. Dignity: intact. Moss: advancing. Morale: photosynthesizing.", None, True),
]
pete_auto2 = [
    ("entry", "npc", "A tumbleweed would understand me. A tumbleweed would KNOW. ...I would trade one cousin for a single tumbleweed.", None, True),
]
pete_spec = {
    "id": "cactuspete", "name": "Cactus Pete", "collision": (18, 72), "walk_speed": 40,
    "patrol": 60, "cell_w": 76, "cell_h": 76,
    "rows": {"idle": 4, "walk": 4}, "walk_fps": 2, "idle_fps": 2,
    "traits": {"sociability": -0.4, "diligence": 0.4, "risk_tolerance": 0.7},
    "stats": {"trust": 50.0, "favor": 52.0, "anger": 15.0, "talk_need": 10.0},
}

# ============================================================ 8. CORVIN
corvin_dialog = {
    "casual": [
        ("entry", "npc", "Hold still— no, YOU hold still, you're a landmark now. There. 'Anonymous figure, height approximate, gait: northwest-tending.' You're official. Page two-forty.",
         [("map", "Ask about the map.", "map"),
          ("landmark", "Object to being a landmark.", "landmark")], False),
        ("map", "npc", "The complete map. Every road, ridge, ditch, and questionable puddle from the west cliffs to the east ridge. Eleven years. Three boots. One very boring decade of evenings— no. No, magnificent evenings. All of them. Every single— they were fine.",
         [("boots3", "Ask about the three boots.", "boots3")], False),
        ("boots3", "npc", "Boot one: the marsh. Boot two: also the marsh, different year, same marsh. Boot three was stolen by a bird who I now respect deeply and have mapped the nest of. She's on page ninety. She earned it.", None, True),
        ("landmark", "npc", "Everyone's a landmark. I mapped the flower lady— 'flora, red, purpose: unclear, possibly signal.' She threw a pebble at me. The pebble is on page two-forty-one. Accuracy demands it.",
         [("signal2", "Ask about the signal.", "signal2")], False),
        ("signal2", "npc", "The red flower on the yeti's cart. Placement too deliberate for wind. Poppy denies everything, which I've mapped as 'confirmation, denied.' Her face went the color of the flower. Also mapped.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "A compliment! Logged: 'local approval, unsolicited, slightly suspicious, probably sincere.' That last part is rare. Most compliments come from people who want to be unmapped. You're already mapped, so... thank you. Genuinely.",
         [("unmapped", "Ask to be unmapped.", "unmapped")], False),
        ("unmapped", "npc", "Unmapping is against the code. BUT— there's a footnote system. I can downgrade you to 'terrain feature, minor.' It's the best anyone gets. Even I'm a terrain feature. Page one. Center fold.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Interesting. INTERESTING. Flutter detected: yours, at my presence. Pulse elevated: mine, at yours. This is either romance or a cartography error and I have made BOTH before.",
         [("romance", "Suggest romance.", "romance")], False),
        ("romance", "npc", "Then it goes on the map. 'Here, a moment, mutually significant.' ...That's the most romantic thing I own. The map is my diary. You're in the diary now. Mind the boot bird— she gets jealous.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Noted. 'Subject: hostile. Cartographer: still correct.' The map doesn't require affection, only accuracy. ...The page about you is suddenly very detailed. Coincidence. Definitely coincidence.",
         [("page", "Ask what's on the page.", "page")], False),
        ("page", "npc", "'Small, rude, walks like the northwest wind.' That's you now. I could add 'occasionally apologetic.' That part's up to you. The ink dries slowly. Unlike my patience, which dried in year six.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "I don't gossip. I CROSS-REFERENCE. And the cross-references are damning: the hunter, Aldwin, has walked past the same 'invisible' golden slime trail forty-one times. Forty-one. It's behind him. It's ALWAYS behind him.",
         [("behind", "Tell him the slime is behind ALDWIN.", "behind")], False),
        ("behind", "npc", "Behind— of course. BEHIND. The mapping was right and the man was wrong. This is why maps should govern. I'm noting this in the almanac of things I'll never tell him, volume three.", None, True),
    ],
}
corvin_auto1 = [
    ("entry", "npc", "Pacing the eastern stretch... forty-two paces, one missing. Forty-two and a HALF? Unacceptable. Half-pace error. The ditch deepened? No. The BOOT settled. It's always the boot.", None, True),
]
corvin_auto2 = [
    ("entry", "npc", "Field note: sunset at the ridge, gold over green, wind low. Some pages aren't for the map. Some pages are just... for having.", None, True),
]
corvin_spec = {
    "id": "corvin", "name": "Corvin", "collision": (14, 104), "walk_speed": 105,
    "patrol": 320, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 3}, "walk_fps": 6, "idle_fps": 1,
    "traits": {"sociability": 0.45, "diligence": 0.85, "risk_tolerance": 0.3},
    "stats": {"trust": 68.0, "favor": 66.0, "curiosity": 65.0, "talk_need": 25.0},
}

# ============================================================ 9. POPPY
poppy_dialog = {
    "casual": [
        ("entry", "npc", "Flowers! Fresh this morning! This one means 'welcome,' this one means 'you seem nice,' and THIS one means 'I have no idea but it's pretty.' That's most of them, honestly. Flower language is very forgiving.",
         [("mean", "Ask what flower would suit YOU.", "mean"),
          ("buy2", "Buy a 'welcome' flower.", "buy2")], False),
        ("mean", "npc", "Hmm! You're a... daisy with oak leaves. Cheerful outside, stubborn underneath. It's a compliment! The oak part is a compliment. Mostly. Take the daisy.",
         [("daisy", "Accept the daisy.", "daisy")], False),
        ("daisy", "npc", "First one's free! Second one's a copper. Third one's a mystery, because nobody's ever bought a third one. Be the first. Make history.", None, True),
        ("buy2", "npc", "Wonderful! Wrapped in dock leaf so it stays fresh. If it wilts, stand it in water overnight— it'll rally. Most things do.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Oh stop— no wait, don't stop, I live on this. You have a good petal-face, you know that? Faces are like petals. Some open up easy. Yours opens easy.",
         [("petal", "Return the compliment.", "petal")], False),
        ("petal", "npc", "See! Easy. That's going to keep me smiling through the whole afternoon slump, which by the way is real, the flowers get droopy at three and so do I.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Oh! Well. A red flower means passion and I am NOT giving you one of those unsupervised— those are for the matchmaking ledger only. You want... hm. A tulip. Tulips are 'let's see where this goes.' Very responsible flower.",
         [("tulip", "Accept the tulip.", "tulip"),
          ("ledger", "Ask about the matchmaking ledger.", "ledger")], False),
        ("tulip", "npc", "One tulip. Keep it in water, keep your expectations in water too— nice and low and fresh. That's the whole trick and it's free.", None, True),
        ("ledger", "npc", "It's a real ledger! Names in one column, 'suited to' in the next, 'absolutely not' in the third. The third column has the most names but the first column has the most STORIES. Corvin and I are in column one, by the way. Still deciding. Flowers take time.", None, True),
    ],
    "insult": [
        ("entry", "npc", "...Would you look at that. Even nettles make good soup, you know. You're my nettle for today. I'm going to go be quiet with the roses for a minute. They listen beautifully.",
         [("roses", "Apologize to Poppy.", "roses")], False),
        ("roses", "npc", "Apology accepted, nettle. Here— this is a 'fresh start' sprig. On the house. The house being me. I'm the house.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "I don't gossip, I MATCHMAKE, which is gossip with a purpose. Current project: the witch and the mapmaker. He measured my signal flower and I nearly fainted. Progress! Current struggle: the knight in full armor. Can't match what you can't see. Can't see what never comes off.",
         [("armor", "Ask about the armored knight.", "armor"),
          ("witchmap", "Ask about the witch and mapmaker.", "witchmap")], False),
        ("armor", "npc", "Marlow. I offered a 'you, unwound' flower— a blossomy thing, very symbolic. They said, quote, 'the armor stays.' I put them in the 'mystery' column, which is a fourth column I invented just for them.", None, True),
        ("witchmap", "npc", "Fenwick keeps forecasting rain near where Corvin maps, on purpose I think, because he always looks up. And HE walks the west road at rain-o'clock even though his map says it's the long way. Neither of them sees it. I see everything. I sell flowers on the main road.", None, True),
    ],
}
poppy_auto1 = [
    ("entry", "npc", "Water rounds, water rounds... drink up, drink up... the jasmine gets a little, the ferns get a lot, and the nettle— the nettle gets talked to, gently, forever.", None, True),
]
poppy_auto2 = [
    ("entry", "npc", "Ledger check: two matches pending, one mystery column, zero regrets. The tulips agree. I asked them.", None, True),
]
poppy_spec = {
    "id": "poppy", "name": "Poppy", "collision": (14, 108), "walk_speed": 100,
    "patrol": 170, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 6}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.95, "diligence": 0.6, "risk_tolerance": 0.1},
    "stats": {"trust": 78.0, "favor": 82.0, "talk_need": 55.0, "love": 10.0},
}

# ============================================================ 10. LILA
lila_dialog = {
    "casual": [
        ("entry", "npc", "Hey. Before anything else— is this yours? ...No? How about this button? ...Also no. Weird. Fine. Keep your pockets then. Name's Lila. Retired. FROM WHAT, you ask? Nothing you can prove.",
         [("pockets", "Ask what else she has.", "pockets"),
          ("retired", "Ask about retirement.", "retired")], False),
        ("pockets", "npc", "A spoon— Bumble says it's his, Bumble says EVERYTHING is his. A bootlace, probably the toy's. Half a map— Corvin's, don't tell him, the half is the boring half. And a pebble. Rosa threw it at Corvin. It's got history. Everything's got history if you hold it long enough.",
         [("return", "Ask if she returns things.", "return")], False),
        ("return", "npc", "Eventually! Usually to the wrong pocket, but the INTENT is there. Old habits pick things up. New me puts them back. The lag between those two is where I live now.", None, True),
        ("retired", "npc", "Three rules of retirement: don't take from anyone who'd miss it, don't take from anyone who'd catch me, and don't take anything at all. Rule three's new. Rule three's HARD.",
         [("rule3", "Ask why rule three is hard.", "rule3")], False),
        ("rule3", "npc", "Because pockets are RIGHT THERE. At hip height! Waving at me! You ever quit anything? Then you know. The hands remember. The hands always remember.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Clean reputation AND a kind mouth? Careful. People used to pay me to say nice things. Now I say 'em for free and it feels illegal. ...Thanks. Genuinely. That one's going in the good-days pile.",
         [("pile", "Ask about the good-days pile.", "pile")], False),
        ("pile", "npc", "Retirement's got a ledger like any trade. Good days on one side, close calls on the other. Today? Good side. Your fault.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Whoa whoa. Look— you're fun. I'm fun. But the last person who sweet-talked me woke up missing a lucky coin and gained a very specific set of memories. I'm not that person anymore. Mostly. Sixty percent.",
         [("coin", "Ask about the lucky coin.", "coin")], False),
        ("coin", "npc", "Kept it for a year. Bad luck the whole year— for everyone AROUND me, none for me. That's when I figured out the coin was fine and I was the problem. Returned it. Things got quiet. Quiet's underrated.", None, True),
    ],
    "insult": [
        ("entry", "npc", "...Y'know what's funny? Ten years of people saying worse, and it's the honest ones that stick. You want a tip? Don't quit being honest. Just quit being here.",
         [("leave", "Walk away.", "leave"),
          ("stay", "Stay anyway.", "stay")], False),
        ("leave", "npc", "Smart. No hard feelings— see, that's the new me. The old me would've already had your belt. It's a good belt. I noticed professionally.", None, True),
        ("stay", "npc", "...Huh. Usually they leave. Fine. FINE. You get the button back. The nice one. Not the corroded one. That one's mine forever.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Gossip's the one thing I can still lift without guilt. Latest: the toy— Wobbles— has been trading buttons for winding time, and somebody's been OVERWINDING it on purpose. Frame job. The toy can't even reach its own key.",
         [("who", "Ask who's overwinding.", "who")], False),
        ("who", "npc", "Isn't it obvious? The only one in the village with nothing to do and sticky enough hands to not leave prints— ...no. Not me. RETIRED. But I know the type. Watch the benches. The benches know things.", None, True),
    ],
}
lila_auto1 = [
    ("entry", "npc", "Left pocket: mine. Right pocket: mine. Coat pocket: mine. Inventory complete. ...It's not stealing if you inventory YOURSELF, that's just... thorough.", None, True),
]
lila_auto2 = [
    ("entry", "npc", "Somebody dropped a coin by the market stall. I stood guard over it for twenty minutes till they came back. Twenty! The new me is SO slow.", None, True),
]
lila_spec = {
    "id": "lila", "name": "Lila", "collision": (14, 110), "walk_speed": 125,
    "patrol": 280, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 3}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.5, "diligence": 0.35, "risk_tolerance": 0.6},
    "stats": {"trust": 58.0, "favor": 62.0, "suspicion": 12.0, "talk_need": 30.0},
}

NPCS_PART1 = [
    (garrick_spec, garrick_dialog, garrick_auto1, garrick_auto2, "male"),
    (yolanda_spec, yolanda_dialog, yolanda_auto1, yolanda_auto2, "female"),
    (bumble_spec, bumble_dialog, bumble_auto1, bumble_auto2, "neutral"),
    (grim_spec, grim_dialog, grim_auto1, grim_auto2, "male"),
    (rosa_spec, rosa_dialog, rosa_auto1, rosa_auto2, "female"),
    (fenwick_spec, fenwick_dialog, fenwick_auto1, fenwick_auto2, "female"),
    (pete_spec, pete_dialog, pete_auto1, pete_auto2, "male"),
    (corvin_spec, corvin_dialog, corvin_auto1, corvin_auto2, "male"),
    (poppy_spec, poppy_dialog, poppy_auto1, poppy_auto2, "female"),
    (lila_spec, lila_dialog, lila_auto1, lila_auto2, "female"),
]


def build_part1():
    out = []
    for spec, dialog, auto1, auto2, gender in NPCS_PART1:
        npc_id = spec["id"]
        res = {k: T(npc_id, "player_talk_%s" % k, v) for k, v in dialog.items()}
        talk = write_talk_profile(npc_id, spec["name"], gender, res)
        c1 = write_dialogue(npc_id, "autonomous_1", SPEAKERS, auto1)
        c2 = write_dialogue(npc_id, "autonomous_2", SPEAKERS, auto2)
        auto = write_auto_profile(npc_id, spec["name"], [c1, c2])
        portrait_ext = NPC_ART_EXTENSIONS.get(npc_id, "png")
        portrait = "res://images/sprites/characters/realtest2_npcs/%s_portrait.%s" % (npc_id, portrait_ext)
        scene = write_npc_scene(spec, talk, auto, portrait)
        out.append((npc_id, scene))
        print("%s: scene + %d dialogues" % (npc_id, len(dialog) + 2))
    return out


if __name__ == "__main__":
    build_part1()
    print("PART1_OK")
