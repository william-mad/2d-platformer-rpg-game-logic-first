"""Realtest2 NPC content spec, part 2 (NPCs 11-20)."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from realtest2_npc_emitters import (
    NPC_ART_EXTENSIONS, write_dialogue, write_talk_profile,
    write_auto_profile, write_npc_scene,
)

SPEAKERS = {"npc": "npc", "player": "player"}


def T(npc_id, key, nodes):
    return write_dialogue(npc_id, key, SPEAKERS, nodes)


# ============================================================ 11. MARLOW
marlow_dialog = {
    "casual": [
        ("entry", "npc", "...The armor stays. Ask your next question. Everyone does. It's always the same three, in the same order. You may begin.",
         [("q1", "Question one: aren't you hot?", "q1"),
          ("q3", "Skip to question three: who are you?", "q3")], False),
        ("q1", "npc", "Yes. Question two is 'how do you eat,' and the answer is: carefully, through the visor slot, with a very long spoon. I commissioned the spoon. The smith asked no questions. Good smith.",
         [("q2", "Ask question two anyway.", "q2")], False),
        ("q2", "npc", "You just did. You see how this works? Nothing personal is ever new. ...The soup was leek, if you must know. It was adequate.", None, True),
        ("q3", "npc", "Marlow. That is all of the answer you get, and more than the last person got. ...You didn't ask question two. People always ask question two. You went around it.",
         [("around", "Note that you're observant.", "around")], False),
        ("around", "npc", "...Noted. The armor stays, but for you, the visor tilts. That's as close to a smile as I get, these days. Don't spend it all at once.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Compliments glance off plate steel. That is the point of plate steel. ...But the dents, if you must know, are from a lance, a door, and a very determined goose. The goose dent is the honorable one.",
         [("goose", "Ask about the goose.", "goose")], False),
        ("goose", "npc", "It held the bridge. Alone. Against my entire company. For an afternoon. I retreated first— the honor demanded it. The goose is somewhere still, holding some other bridge. I polish its dent.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "You are addressing a full suit of armor with intent. I respect the audacity and question the physics. Whatever you're imagining— the reality is rattling, sweaty, and sworn to an oath I don't discuss.",
         [("oath", "Ask about the oath.", "oath")], False),
        ("oath", "npc", "...Nice try. The visor closes now. Not out of offense— out of a courtesy. Some doors are better with the paint still on them.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Words have a documented armor penetration of zero. I've stood under artillery of insults from people with actual titles. You'll need siege equipment. Come back with siege equipment.",
         [("siege", "Promise to return with siege equipment.", "siege")], False),
        ("siege", "npc", "...That's the first original response in six years. Very well. Siege day shall be anticipated. Bring refreshments. The spoon requires a squire.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "A helmet hears what a face would interrupt. Item: the healer's story-book has a page for me. It reads 'the armor is the answer, stop asking.' She is the only one who stopped asking. Item two: the skeleton checks on me at night, thinks I sleep standing. I let him believe it. It's kinder than the truth.",
         [("truth", "Ask about the truth.", "truth")], False),
        ("truth", "npc", "The truth is I LIKE standing at night. The oath is done. The war is done. The standing remains. ...You'll not repeat that. The armor stays, and so does the sentence.", None, True),
    ],
}
marlow_auto1 = [
    ("entry", "npc", "...Armor check. Left pauldron: intact. Right: intact. Visor: closed. Goose dent: polished. All is as it was. All is as it should be.", None, True),
]
marlow_auto2 = [
    ("entry", "npc", "(the quiet rattle of a night watch, kept for no one, kept anyway)", None, True),
]
marlow_spec = {
    "id": "marlow", "name": "Marlow", "collision": (18, 176), "walk_speed": 65,
    "patrol": 90, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 2, "fight": 2}, "walk_fps": 3, "idle_fps": 1, "fight_fps": 6,
    "traits": {"sociability": -0.1, "diligence": 0.9, "risk_tolerance": 0.8},
    "stats": {"trust": 55.0, "favor": 58.0, "talk_need": 8.0, "suspicion": 10.0},
}

# ============================================================ 12. WOBBLES
wobbles_dialog = {
    "casual": [
        ("entry", "npc", "*click click* Hello! Wobbles is: WOUND! Fully! It happened TODAY! A stranger with... with click click... KIND HANDS... wound Wobbles at the market! Fourteen turns! FOURTEEN!",
         [("fourteen", "Ask if fourteen turns is a lot.", "fourteen"),
          ("trade", "Ask about the button trade.", "trade")], False),
        ("fourteen", "npc", "Personal record is SEVENTEEN. At seventeen, Wobbles does not walk. Wobbles BECOMES THE DITCH. Fourteen is... *click*... sporty but survivable. Wobbles calls it 'the fun zone.'",
         [("ditch", "Ask about the ditch.", "ditch")], False),
        ("ditch", "npc", "Tuesday. Windy day. Wobbles vibrated DOWNHILL for one hundred steps. Found seventeen buttons in the mud! The ditch GAVE BACK. Wobbles apologizes to no ditch.", None, True),
        ("trade", "npc", "Buttons are money! One small button = one winding, courtesy of friendly strangers. One LARGE button = three windings PLUS protection from pebbles. Wobbles has never needed protection from pebbles. Wobbles keeps the option OPEN.",
         [("rates", "Check the exchange rates.", "rates")], False),
        ("rates", "npc", "Today's rates: shiny button— two windings. Bootlace— one winding, must be returned to the toy Lila, she counts them. Spoon— *click*— spoon is NOT currency. Spoon is Bumble's. Wobbles learned this at GREAT personal vibration.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "*click click click* (that is fast clicking. that is JOY clicking.) Wobbles has been called: sturdy, windup, and 'please slow down.' NOBODY has called Wobbles RELIABLE. Until today. Wobbles needs... one moment.",
         [("moment", "Give Wobbles a moment.", "moment")], False),
        ("moment", "npc", "...Wobbles has filed the moment under 'best.' The 'best' file has: today, the ditch, and the first winding. You are IN THE FILE. The file is LOAD-BEARING.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "*click* Wobbles is FLATTERED but Wobbles is MARRIED. To ADVENTURE. Also to the ditch, platonically, after the divorce from standing still. You are very kind! Wobbles gives you the friend discount! It is one winding! Come by anytime!",
         [("friend", "Accept the friend discount.", "friend")], False),
        ("friend", "npc", "*CLICK* Friendship logged! Ledger updated! The ledger is a rock Wobbles keeps the shiny button under. Same thing!", None, True),
    ],
    "insult": [
        ("entry", "npc", "*click* ...*click* ...Wobbles' spring has slowed. Wobbles will now process this in the ditch. The ditch takes all sizes of feelings. *click* (it is a small, slow click)",
         [("rewind", "Wind Wobbles gently.", "rewind")], False),
        ("rewind", "npc", "*click-click-click!* RECOVERY! Full power! The winding was gentle and the spring forgives! Wobbles forgets the words but keeps the lesson: you rewind what you wound. Wobbles loves a rhyme! *CLICK*", None, True),
    ],
    "gossip": [
        ("entry", "npc", "*click* Wobbles KNOWS things! Small things! Ground-level things! The bat, Echo, drops poetry scraps at dusk ON PURPOSE where people step! The poet- Batman says 'art should ambush!' Wobbles agrees! Wobbles IS an ambush of joy!",
         [("poetry", "Ask about the poetry.", "poetry")], False),
        ("poetry", "npc", "Yesterday's scrap said: 'the moon is a hole the night wore through.' Wobbles does not understand! Wobbles keeps it under the shiny button rock anyway! Some things are currency for the INSIDE!", None, True),
    ],
}
wobbles_auto1 = [
    ("entry", "npc", "*click* Step, step, step, step— WOBBLE— step! The pattern holds! The pattern ALWAYS holds until it doesn't and then: DITCH! Either way: WIN!", None, True),
]
wobbles_auto2 = [
    ("entry", "npc", "*click* Inventory: one shiny button (capital), one rock (the bank), zero regrets (inherited). Business is GOOD.", None, True),
]
wobbles_spec = {
    "id": "wobbles", "name": "Wobbles", "collision": (10, 44), "walk_speed": 150,
    "patrol": 300, "cell_w": 80, "cell_h": 80,
    "rows": {"idle": 1, "walk": 4}, "walk_fps": 9, "idle_fps": 1,
    "traits": {"sociability": 0.8, "diligence": 0.1, "risk_tolerance": 0.9},
    "stats": {"trust": 82.0, "favor": 85.0, "talk_need": 40.0, "energy": 95.0},
}

# ============================================================ 13. ECHO
echo_dialog = {
    "casual": [
        ("entry", "npc", "Ah! A ground-walker pauses beneath my branch. Suspend your sighs— I work in verse. 'I hang where the thought flows slow, / where the feet of the village pass low, / and the dusk drops lines I steal— / for poetry, child, is mostly zeal.' ...It's a draft. They're all drafts.",
         [("draft", "Ask about the draft.", "draft"),
          ("recite", "Request another poem.", "recite")], False),
        ("draft", "npc", "Every poem is a draft until the poet dies, and I refuse— REFUSE— to finalize. The dead skeleton down the road keeps asking for my 'collected works.' Collected! I've scattered them ON PURPOSE. The village steps on them. That's called DISTRIBUTION.",
         [("scrap", "Admit you stepped on a scrap.", "scrap")], False),
        ("scrap", "npc", "You STEPPED on it? Then it found its reader! Do you know how many poems end unread in drawers? Yours ended underfoot, pressed into the sole of a hero. That's publication, that's ANNOTATION, that's— I'm framing that boot.", None, True),
        ("recite", "npc", "'The moon is a hole the night wore through, / the stars are the crumbs of the dark's fondue, / the dawn is a yawn in the sky's soft jaw—' ...it needs work. The fondue is doing heavy lifting.",
         [("fondue", "Defend the fondue.", "fondue")], False),
        ("fondue", "npc", "You DEFEND the fondue? ...Perhaps you have the ear for it. Perhaps the fondue stays. Perhaps— no. No, I can't commit. It stays a draft. Everything stays a draft. That's the art.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "A patron! 'The critic swoons, the verse takes wing, / an audience— the second-best thing.' The first-best thing is a patron who PAYS, but this economy runs on vibes and berries.",
         [("berries", "Offer a berry.", "berries")], False),
        ("berries", "npc", "Sponsorship! SECURED! The berry will be eaten ceremonially at sundown, before the good stanza. You are now mentioned in the acknowledgments: 'to the generous boot, who stepped, and gave.'", None, True),
    ],
    "flirt": [
        ("entry", "npc", "'The moth adores the lantern's lie, / the tide adores the unmoved sky—' careful, ground-walker. Bats love in circles. We orbit, we swoon, we bonk into things. You'd be the lantern. Lanterns get burned.",
         [("bonk", "Accept the risk of bonking.", "bonk")], False),
        ("bonk", "npc", "'...And still the moth says: light me twice.' Very well, lantern. Fly at dusk, under my branch, where the scraps fall. Mind the bonk. The bonk is part of the courtship. I don't make the rules of aerodynamic romance.", None, True),
    ],
    "insult": [
        ("entry", "npc", "'The critic strikes! The meter bleeds! / He tramples on my iambic needs!' ...Honestly? The passion is noted, the scansion of your insult was CRIMINAL, and I've been workshopped by crows. Crows, friend. Bring better verbs.",
         [("verbs", "Bring better verbs.", "verbs")], False),
        ("verbs", "npc", "'He circled back with sharper knives— / and thus the poem and poet thrives.' ...Acceptable. You've been promoted from critic to editor. The pay is identical: nothing, and more drafts.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "From the canopy I see the whole village, poet! The yeti saves the last scoop every day— one scoop, wrapped, set aside. For WHOM? The verse writes itself: 'a cone kept cold for a name unspoken.' I ask; she says 'inventory error.' Inventory does not ERROR daily.",
         [("name", "Guess the name.", "name")], False),
        ("name", "npc", "Grim! The skeleton! She saves it for the skeleton who cannot even TASTE it! When I asked him, he said: 'it's not about the taste.' And then— I could not write for a day. It was too finished. Some poems come pre-written by the village itself.", None, True),
    ],
}
echo_auto1 = [
    ("entry", "npc", "'Branch to branch, the rumor flies, / the market cheats with honest sighs...' hm. HMM. The sighs are doing nothing. The sighs are DECORATIVE. Rewrite at dusk.", None, True),
]
echo_auto2 = [
    ("entry", "npc", "Dusk shift begins. Scraps deployed: one by the bench, one by the cart, one— for the ambitious— mid-road. The village shall step on art and call it Tuesday.", None, True),
]
echo_spec = {
    "id": "echo", "name": "Echo", "collision": (14, 40), "walk_speed": 120,
    "patrol": 220, "cell_w": 80, "cell_h": 80,
    "rows": {"idle": 4, "walk": 4}, "walk_fps": 6, "idle_fps": 3,
    "traits": {"sociability": 0.7, "diligence": 0.5, "risk_tolerance": 0.3},
    "stats": {"trust": 70.0, "favor": 74.0, "talk_need": 35.0, "curiosity": 50.0},
}

# ============================================================ 14. MIRA
mira_dialog = {
    "casual": [
        ("entry", "npc", "Pick a card— no wait, wrong bit. Watch the coin. Coin goes up... coin is gone. Coin is behind your ear— no, OTHER ear— okay the coin is just gone, it's a whole thing, I'm workshopping it. Mira. Magician. Semi-retired. The 'semi' is doing forty percent of the work.",
         [("coin2", "Ask where the coin went.", "coin2"),
          ("magic", "Ask about the magic.", "magic")], False),
        ("coin2", "npc", "Funny story. There's a coin shortage in my act because there's a coin shortage in my HISTORY. Every coin I've ever vanished stayed vanished. Old habits. The 'semi-retired' part is me returning them by mail. Anonymous mail. Very legal.",
         [("mail", "Ask about the anonymous mail.", "mail")], False),
        ("mail", "npc", "Plain wrapping, no return address, one coin, one note that says 'found this.' Ninety-two sent, ninety-two delivered. The postman asks no questions. The postman has also lost coins. We have an understanding.", None, True),
        ("magic", "npc", "Real magic or sleeve magic? Yes. ...Fine, sleeve, mostly. But ONE trick is real: I can tell what a person's holding from across the market. Watches, coins, one very guilty ham. It's not a gift. It's a symptom of my previous career.",
         [("ham", "Ask about the guilty ham.", "ham")], False),
        ("ham", "npc", "Pressed against a coat, warm, heart-shaped lump, glancing at the butcher every four seconds. That ham had PLANS. I said nothing. Even semi-retirement has professional ethics.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Careful, compliment a magician and the act improves. Confidence is sleight of hand's fuel. ...You know what, today the coin landed. Watch— up, gone, YOUR POCKET. Check it. Go on. Check it.",
         [("check", "Check your pocket.", "check")], False),
        ("check", "npc", "That's the ninety-third. 'Found this.' Consider yourself mailed, in person. That one's yours to keep— first coin I've ever GIVEN. The note's implied: thanks for watching.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Smooth. Trained-smooth. You've practiced that line on a mirror or a merchant. I only flirt— semi-professionally— so let's establish stakes: loser buys the winner a glacier cone at the yeti's cart, winner explains the trick, LIAR does both.",
         [("accept", "Accept the terms.", "accept")], False),
        ("accept", "npc", "Coin's in the air— no peeking— and it's... postponed. I'm not losing on day one. Walk with me sometime, ground-level, and we'll see whose hands are quicker. Bring a coin you can bear to lose.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Wow. Undressed by words, no sleeves needed. ...You know what the old me would do? Nothing. You'd never even feel it. The new me just lets it land. It lands WORSE, honestly. Whoever said honesty heals never had it thrown mid-market.",
         [("apologize3", "Apologize, sincerely.", "apologize3")], False),
        ("apologize3", "npc", "Sincere. Sincerity's the one trick I never learned— watch, it's making my hands shake. ...Apology accepted. Keep the coin. The one you didn't steal today is the one that counts.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Magician's gossip comes with a disclaimer: I see everything, I verify forty percent. The healer, Doe— her locked story book? I've SEEN it. Didn't touch it. Growth. But here's the verified part: there's a blank page at the front, labeled 'MY story.' Nothing written. Yet.",
         [("blank", "Ask about the blank page.", "blank")], False),
        ("blank", "npc", "Everyone else's cure is in there, indexed, dated. Her own page: empty. She trades stories all day and keeps none for herself. If you ever get sick, tell her a story ABOUT her. Watch the pen hover. Report back. I have a bet with myself.", None, True),
    ],
}
mira_auto1 = [
    ("entry", "npc", "Rehearsal: coin, up, gone— no. AGAIN: coin, up, gone— STILL NO. ...The coin is in my sleeve. The coin has ALWAYS been in my sleeve. The trick is honesty and I'm not ready for it.", None, True),
]
mira_auto2 = [
    ("entry", "npc", "Coin ninety-four wrapped and addressed. 'Found this.' ...The postman nods. The system works. The system is the only magic that matters anymore.", None, True),
]
mira_spec = {
    "id": "mira", "name": "Mira", "collision": (14, 116), "walk_speed": 115,
    "patrol": 240, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 4, "fight": 2}, "walk_fps": 7, "idle_fps": 1, "fight_fps": 6,
    "traits": {"sociability": 0.6, "diligence": 0.4, "risk_tolerance": 0.5},
    "stats": {"trust": 60.0, "favor": 63.0, "suspicion": 8.0, "talk_need": 35.0},
}

# ============================================================ 15. DOE
doe_dialog = {
    "casual": [
        ("entry", "npc", "Clinic's open. Sit— no, you're not sitting, you're standing, which tells me: not sick, just curious. That's free. Briefly. I'm Doe. I cure what ails you for one story. No coin. Stories hold value when coin's been through a market crash or two.",
         [("ailment", "Ask what could ail you.", "ailment"),
          ("story", "Ask what makes a good story.", "story")], False),
        ("ailment", "npc", "Diagnosis, free of charge: mild protagonist syndrome. Symptoms— walking INTO things instead of around them, asking strangers questions, an inexplicable ability to find trouble and survive it. No cure. It's terminal. You'll live a big life. Next patient.",
         [("terminal", "Ask about terminal cases.", "terminal")], False),
        ("terminal", "npc", "Terminal just means 'the end of the sentence.' I decide where sentences end. I'm a healer, not a poet— that bat handles endings. Mine just happen to be survivable.", None, True),
        ("story", "npc", "True ones, ideally. The truth wiggles differently than a lie. Lies lay flat. Truth has a pulse. ...I once got a farmer's fever down with a story about a goat who thought it was the mayor. Healed him AND the goat attended council for a month. Everybody won.",
         [("book2", "Ask about the story book.", "book2")], False),
        ("book2", "npc", "Leather, locked, indexed A through Z. Your page is under 'B'— 'brave, stupid, or both.' It's a COMPLIMENT. The 'B' pages have the best survival rates. Coincidence? Filed under 'pending.'", None, True),
    ],
    "compliment": [
        ("entry", "npc", "...Careful. Healers take compliments as symptoms. Elevated mood, color in the cheeks, sudden generosity— that's either gratitude or onset of something. Sit down. This might take a while. I'm in no hurry. The book has room.",
         [("page2", "Ask what your page says now.", "page2")], False),
        ("page2", "npc", "Amended: 'brave, stupid, or both— kind. Possibly all three.' The ink's still wet. It dries however you behave next. No pressure. Immense pressure.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Flirting with your physician is a symptom, you know. Elevated pulse, dilated pupils— oh, don't apologize, it's the most common ailment in the village. I caught it once myself. Chronic. Manageable. ...Complicated.",
         [("complicated", "Ask about her case.", "complicated")], False),
        ("complicated", "npc", "Mine? I traded stories with someone all one winter. Then I ran out of stories that weren't about them. The page at the front of the book— that one's mine. It's blank. Physician's rule: heal thyself, last. ...Next patient. Really. Go.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Mm. Bitterness, acute, presenting as hostility. Common around market close. Prescription: one good night's sleep and something warm that isn't your own opinion. Return if symptoms persist— the story of WHY you're like this can be my fee.",
         [("why", "Tell a small piece of why.", "why")], False),
        ("why", "npc", "...Filed. Not under 'B.' Under 'H'— 'human, trying.' That page has the thickest file in the book and the best outcomes. Drink water. Mean it less tomorrow.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Healer's privilege: everyone tells me everything eventually. The armored one, Marlow— armor never comes off, we established that. But the left greave rattles loose, and every fortnight, at my door, pre-dawn, they hold it out THROUGH the dark and say nothing while I tighten it. That's the whole appointment. I've stopped charging for it.",
         [("greave", "Ask why no charge.", "greave")], False),
        ("greave", "npc", "Some payments aren't stories. Some payments are being trusted at pre-dawn with the one piece that could come off. ...The book stays locked. But THAT page— I wrote it in pencil.", None, True),
    ],
}
doe_auto1 = [
    ("entry", "npc", "Inventory: willow bark, clean cloth, honey... honey's low again. Bumble 'quality inspected' it. Diagnosis of Bumble: incurable, beloved, sticky.", None, True),
]
doe_auto2 = [
    ("entry", "npc", "The front page stays blank another day. ...Good. Blank means nothing's ended. In my line of work, blank is the healthiest thing a page can be.", None, True),
]
doe_spec = {
    "id": "doe", "name": "Doe", "collision": (14, 100), "walk_speed": 95,
    "patrol": 160, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 5}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.65, "diligence": 0.75, "risk_tolerance": -0.3},
    "stats": {"trust": 75.0, "favor": 76.0, "talk_need": 30.0, "sadness": 8.0},
}

# ============================================================ 16. NYX
nyx_dialog = {
    "casual": [
        ("entry", "npc", "Shh. Watch. That cloud— 'Gerald.' Gerald is moving east-northeast at a stately pace, which means... clear skies through the week. Absolutely certain. Gerald has never lied to me. Gerald has been wrong SEVENTEEN times, but he has never lied. There's a difference.",
         [("gerald", "Ask about Gerald.", "gerald"),
          ("seventeen", "Ask about the seventeen times.", "seventeen")], False),
        ("gerald", "npc", "I name them all. Gerald, Big Susan, The Coward, Lamentations, Steve. Steve is the worst. Steve shows up sunny and leaves a downpour. I've stopped inviting Steve to things.",
         [("steve", "Ask about Steve.", "steve")], False),
        ("steve", "npc", "Steve hovered over my solstice picnic for an hour out of pure spite. Ruined the bread. The BREAD, friend. I read the wind perfectly that day. The wind was innocent. Steve did it on purpose. This is documented.", None, True),
        ("seventeen", "npc", "Seventeen documented inaccuracies, all 'unforeseeable atmospheric caprice.' I keep a ledger. The ledger's conclusion so far: the sky is a liar with excellent marketing. Still better than ground facts. Ground facts are just... mud with dates.",
         [("ledger2", "Ask about the ledger.", "ledger2")], False),
        ("ledger2", "npc", "Left page: prediction. Right page: what Steve did instead. At the bottom of each page, one line: 'the sky owes me.' Seventeen pages of debt. When I collect— ONE accurate week— I'm retiring to a cave. Caves don't forecast. Caves COMMIT.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "You think my forecasting is good?! Ha! Correct! It IS good! The execution is where the sky betrays me! I read Gerald perfectly! Gerald acts imperfectly! ...Thank you. Nobody compliments the method. They only remember the mud.",
         [("method", "Compliment the method.", "method")], False),
        ("method", "npc", "'The method is sound, the sky is unsound.' ...I'm putting that on the ledger's cover. Page eighteen opens with hope and ends with whatever Steve wants, as usual.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Flirting? At MY observation post? Bold. The last person who tried got a detailed lecture on cirrus formation and LEFT MID-SENTENCE. You have been warned. The heart, like the sky, is unpredictable— but I'm building a model.",
         [("model", "Ask about the model.", "model")], False),
        ("model", "npc", "Inputs: shared glances, ambient warmth, tolerable silence. Current prediction: ...inconclusive, trending pleasant. The model is young. Give it a season. Or stand closer— for science. The data improves at close range.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Slander! Well— accurate slander. Seventeen counts. But my ACCUSER stands on my observation hill, breathing my clean air, benefiting from my presence like everyone else. The sky owes me SEVENTEEN and you owe me one good prediction's worth of patience.",
         [("patience", "Grant one prediction's patience.", "patience")], False),
        ("patience", "npc", "Then witness: TODAY— no wait, Gerald's shifting. TOMORROW— no, that's Big Susan. ...The day after. The day after, clear skies. Guaranteed. ...Witnessed and logged. Page eighteen. If this one fails I'm blaming you AND Steve equally.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "From up here I see everything the ground tries to hide. The minotaur— gentlest giant alive— gathers herbs at dawn where she thinks no one watches. She picks with TWO fingers. TWO. For a creature that could uproot a tree. And she leaves thanks. To the PLANTS.",
         [("plants", "Ask about the thanks.", "plants")], False),
        ("plants", "npc", "A little bow, two fingers to the soil, a whispered word. I asked the witch about it— Fenwick said some old roads teach that everything you take is owed back. From up here, it looks like the ground forgives her. It never forgives me— I track mud EVERYWHERE. Documented.", None, True),
    ],
}
nyx_auto1 = [
    ("entry", "npc", "Gerald: east-northeast. Big Susan: loitering. The Coward: absent— typical. Steve: ...where's Steve. WHERE'S STEVE.", None, True),
]
nyx_auto2 = [
    ("entry", "npc", "Evening read: the sky blushes coral, winds low, first stars punctual. Log it. The sky is beautiful, which is how it lulls you before Steve.", None, True),
]
nyx_spec = {
    "id": "nyx", "name": "Nyx", "collision": (14, 118), "walk_speed": 100,
    "patrol": 140, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 5}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.55, "diligence": 0.7, "risk_tolerance": 0.2},
    "stats": {"trust": 68.0, "favor": 70.0, "curiosity": 70.0, "talk_need": 40.0},
}

# ============================================================ 17. BRUNHILD
brunhild_dialog = {
    "casual": [
        ("entry", "npc", "Oh! Hello. Mind the baskets— mind— thank you. Brunhild is drying feverfew, and the table is... delicate. Everything Brunhild owns is delicate. Brunhild is not. It is a life of adjustments.",
         [("herbs", "Ask about the herbs.", "herbs"),
          ("adjust", "Ask about the adjustments.", "adjust")], False),
        ("herbs", "npc", "Feverfew for headaches. Willow bark for pain— Doe buys it, Doe is kind. And this one, the purple one? For courage. Not drinking courage. REAL courage. It doesn't work if you don't need it. Most medicine is like that— it meets you halfway.",
         [("courage", "Ask if she needs courage.", "courage")], False),
        ("courage", "npc", "Every market day. Brunhild was feared once. Axes, fires, a ballad— an UNFAIR ballad, the barn was already burning. Now Brunhild sells tea. The tea is good. But hands remember the axe, and the market remembers the ballad, and courage tea sells mostly to... Brunhild.", None, True),
        ("adjust", "npc", "Teacups: crushed, four. Doorframes: bent, two. Handshakes: regretted, several. Brunhild learned to move like the world is made of eggshells. Because it IS. You— you are an eggshell that talks. No offense.",
         [("eggshell", "Take no offense.", "eggshell")], False),
        ("eggshell", "npc", "You stay. You talk. Most scurry. Brunhild's table gets lonely between the eggshells scurrying. ...You may have the good chair. Brunhild reinforced it. For friends. Reinforced chairs are how Brunhild makes friends.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "You... like the tea? The BLEND? Brunhild worked on it three seasons. The pinch of mint was mother's idea— mother's herd wisdom, rest her big heart. ...You have mother's eye for blends. This is the highest compliment Brunhild can give. Please take it. It is heavy.",
         [("blend", "Accept the compliment.", "blend")], False),
        ("blend", "npc", "Then it is yours. The compliment AND the tea. The cup too— no, Brunhild keeps the cup, the cup is reinforced, the cup is the only one that survives Brunhild's joy. You understand.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Oh. OH. Brunhild... is bad at this. Brunhild once lifted a suitor to see over a crowd and forgot to put him down for a league. He liked the view. He did not like the league. Romance requires putting people down at the right time. Brunhild's timing is... still working.",
         [("down", "Note you'd risk the league.", "down")], False),
        ("down", "npc", "...Then hold the basket. If you can hold the basket through market day— gently— through the crowds and the eggshells— Brunhild will make you the courage tea. The good batch. Shared. That is minotaur courtship. Do not drop the basket. The basket is the whole test.", None, True),
    ],
    "insult": [
        ("entry", "npc", "...It is fair. The ballad says worse and rhymes. But the ballad did not stay for the tea. You— you may stay for the tea too, if the words were just wind. Brunhild cannot crush words. Only cups. Only ever cups.",
         [("wind", "Say it was just wind.", "wind")], False),
        ("wind", "npc", "Wind. Yes. The market is windy and Brunhild is broad, it is easy to be blown into harshness. ...Sit. Tea. The reinforced chair. The words blow away. The tea stays. Tea always stays.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Brunhild hears much at herb-time, dawn, alone— people forget dawn has ears. The old knight, Ser Garrick: talks to his knees like veterans. The yeti: saves one scoop daily, wraps it in leaf, sets it on the low wall by the bone-man's road. Every day. The leaf is folded the same. Ritual is love that forgot its words.",
         [("ritual", "Ask if she knows the words.", "ritual")], False),
        ("ritual", "npc", "Brunhild asked the bone-man once. He said: 'we were both at the fourth siege. Different sides.' Then he swept. That is all. Some herbs need no water to grow. ...Drink your tea. It is getting cool. Cool tea is the only tragedy Brunhild permits at this table.", None, True),
    ],
}
brunhild_auto1 = [
    ("entry", "npc", "Two-finger pinch... two fingers... there. The feverfew never feels the harvest. Gentle is a skill. Gentle is the hardest skill. Brunhild practices daily.", None, True),
]
brunhild_auto2 = [
    ("entry", "npc", "Reinforce the chair. Reinforce the cup. Sand the table edge. The world gives Brunhild enough broken things without Brunhild adding.", None, True),
]
brunhild_spec = {
    "id": "brunhild", "name": "Brunhild", "collision": (24, 124), "walk_speed": 65,
    "patrol": 110, "cell_w": 136, "cell_h": 136,
    "rows": {"idle": 4, "walk": 6}, "walk_fps": 5, "idle_fps": 2,
    "traits": {"sociability": 0.4, "diligence": 0.8, "risk_tolerance": -0.5},
    "stats": {"trust": 72.0, "favor": 74.0, "sadness": 10.0, "anger": 5.0},
}

# ============================================================ 18. ISOLDE
isolde_dialog = {
    "casual": [
        ("entry", "npc", "You approach the duelist at ninety-nine. Careful. Everything I say today could be history. Notoriety is a fickle audience— it yawns at ninety-eight, weeps at a hundred. Speak. But speak as if the record books are listening. They are. I rented them.",
         [("record", "Ask about the ninety-nine.", "record"),
          ("rented", "Ask about renting record books.", "rented")], False),
        ("record", "npc", "Ninety-nine sanctioned victories. Fought the ridge champion, the ferry braggart, a very rude goose— no. The goose does not count. The committee says the goose does not count. The goose KNOWS what it did.",
         [("goose2", "Ask about the goose.", "goose2")], False),
        ("goose2", "npc", "It watched my footwork for a season. MIMICKED my footwork. Honked on the beat. Then it took my spot on the champions' bench and the committee called it 'not a sanctioned opponent'— it was RIGHT THERE. Waiting. Formidable. Unsanctioned.", None, True),
        ("rented", "npc", "The record books. Annual rental, steep deposit. Page forty: my name in the winner's column, forty-one consecutive years— no, wait, that's the ARMORED one's page. Marlow. Their page is just dents and geese. We were rivals once. The rivalry is 'they don't know.' It's perfect.",
         [("rivalry", "Ask about the rivalry.", "rivalry")], False),
        ("rivalry", "npc", "I've challenged Marlow eleven times. Eleven! The armor just... tilts. Once. Slowly. Like a bell that declines. It's devastating. It's the most elegant refusal in the valley and it's MINE. Rivalry is just friendship with footwork.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Flattery! Recorded, timestamped— you're fortunate, I log flattery at the hundred mark too. Currently you're at... four. Keep going. Not for me— for the RECORD. The record demands warmth. The record is lonely.",
         [("warmth", "Give warmth for the record.", "warmth")], False),
        ("warmth", "npc", "Five! A milestone. Your name now appears in the footnote of my ledger: 'witnessed by, five warmths.' When I take the hundredth, the bards will ask who believed first. First place, currently: you. Defend your title.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "Ah— a challenge! Wits at dawn? Hearts at dusk? State your preferred blade. Mine is candor— short reach, devastating. Warning: I count EVERYTHING. Flirtation included. There will be a score. There is always a score.",
         [("score", "Accept that there will be a score.", "score")], False),
        ("score", "npc", "Excellent. Current standing: you, one. Me— alarmingly— also one. That's never happened. I'm citing equipment irregularities. My heart rate is NOT regulation. Rematch tomorrow. Bring your best line. I'll bring my best counter. The record books will blush.", None, True),
    ],
    "insult": [
        ("entry", "npc", "HA! A challenger's opening! Count it— insult one, logged, timestamped, witnessed by a bench and a bird. Do you know what this means? This means we're AT WAR. Politely. With words. I've missed this. Nobody's fought me since the ferry braggart moved to the coast.",
         [("war", "Ask about polite war.", "war")], False),
        ("war", "npc", "Rules: one volley per meeting, no striking below the footwear, all wounds honored in the ledger. Your opening was strong but your stance was weak— you insulted me while APOLOGETIC. Never apologize mid-thrust. Come back sharper. I'll be here. Ninety-nine and holding.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Duelist's gossip is scouting reports. The hunter, Aldwin: could take me at range, folds in close conversation— I've seen it, he goes monosyllabic. The knight, Ser Garrick: retired, but the footwork LIVES. I watch him 'water plants.' That's a riposte in slow motion. He knows I know. We nod. It's beautiful.",
         [("riposte", "Ask about the plant riposte.", "riposte")], False),
        ("riposte", "npc", "Watering can in the left hand, right hand free— ALWAYS free— weight on the back foot, eyes on the path not the plants. I asked to duel him ONCE. He said 'recruit, my knees hold the record at seventeen sieges, my knees decline.' The DECLINED VIA KNEES. Poetry. I wept in the ledger.", None, True),
    ],
}
isolde_auto1 = [
    ("entry", "npc", "Form check: en garde, advance, extend, recover— crisp. CRISP. Ninety-nine times crisp. One more crisp than anyone. ...Tomorrow the hundredth. Or a nice nap. The nap is undefeated too.", None, True),
]
isolde_auto2 = [
    ("entry", "npc", "Ledger update: warmths logged, insults logged, goose sightings— ZERO. Suspicious. The goose is planning. The goose is ALWAYS planning.", None, True),
]
isolde_spec = {
    "id": "isolde", "name": "Isolde", "collision": (14, 104), "walk_speed": 110,
    "patrol": 260, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 4}, "walk_fps": 7, "idle_fps": 1,
    "traits": {"sociability": 0.75, "diligence": 0.6, "risk_tolerance": 0.9},
    "stats": {"trust": 66.0, "favor": 68.0, "talk_need": 45.0, "energy": 80.0},
}

# ============================================================ 19. ALDWIN
aldwin_dialog = {
    "casual": [
        ("entry", "npc", "Shh— downwind. ...It's fine. It's gone. Probably. The trail's the thing: see the shine, here, three-leaved, sap-slick? Golden slime. THE golden slime. Twelve years I've tracked it. Twelve. It's personal now. It knows my name. I know its... shine.",
         [("slime", "Ask about the golden slime.", "slime"),
          ("trail", "Ask about the trail signs.", "trail")], False),
        ("slime", "npc", "Golden slime. Bigger than a barrel, smarter than the mayor, faster than regret. Grandmother told me about it— 'the gold that moves,' she said, 'the one quarry you earn.' She tracked it forty years. Never caught it. Handed me the notes on her... on a good day. I track it for both of us now.",
         [("notes", "Ask about the notes.", "notes")], False),
        ("notes", "npc", "Forty years of her handwriting, then mine. Twelve of mine. Same conclusion, both hands, two generations: 'close today.' Every day. Close today. You don't quit a quarry that keeps the sentence in present tense.", None, True),
        ("trail", "npc", "Three signs: the shine— gold sap, doesn't dry like normal slime. The hush— birds stop, mind the hush, the hush is a perimeter. And the SMELL— like warm honey and old coins. You'll know it. You'll never un-know it. Sorry in advance.",
         [("behind2", "Mention it might be behind him.", "behind2")], False),
        ("behind2", "npc", "Behind me. BEHIND— no. No no. Twelve years of 'behind you' pranks from the village children. The mapmaker measured my route and said the trail 'recurs at my own back.' The MAPMAKER. I ask you. ...Turn around for me. Slowly. ...Nothing. OF COURSE nothing. It's a seven-second quarry. I have a four-second turn. The math is cruel.", None, True),
    ],
    "compliment": [
        ("entry", "npc", "Kind words. The trail's lonely— most compliments out here come from echoes and one sarcastic bat. ...You meant that. I can tell. You've got the quiet eyes of someone who's also looked at a thing for a long time. The quarry, the quest, the... whatever it is for you. It's behind you, incidentally. The good things always are.",
         [("quiet", "Accept the hunter's respect.", "quiet")], False),
        ("quiet", "npc", "Respect offered and logged. If you ever want to learn the signs— the shine, the hush, the smell— my door is a tarp, west lean, ridge-side. Tea's pine. Company's welcome. The hunt can share a fire.", None, True),
    ],
    "flirt": [
        ("entry", "npc", "I— hm. Downwind protocol applies to feelings too, apparently. ...Twelve years talking to slimes and birds, my compliments have gone feral. Bear with me: your eyes hold still like a held breath. That's the nicest thing I've said since the tarp. The bar is low. Climb over it carefully.",
         [("climb", "Climb over it carefully.", "climb")], False),
        ("climb", "npc", "...Noted. Warmly. The hush just settled differently— birds stopped, but for once it's not the perimeter. It's just... quiet. Good quiet. The hunt can wait a minute. The hunt has waited twelve years; it can wait a minute more.", None, True),
    ],
    "insult": [
        ("entry", "npc", "Twelve years of 'you'll never catch it.' From mayors, from cousins, from a goose with GRADES of contempt. You're in good company. The company is wrong. The trail was fresh YESTERDAY. The sentence stays present tense. Walk your road, I'll walk mine— mine just shines.",
         [("shine", "Wish him luck.", "shine2")], False),
        ("shine2", "npc", "Luck. Hm. Grandmother said luck is preparation that finally got addressed. Take the lean-to tomorrow, there's tea in it for you either way. The hunt provides. Slowly. But it provides.", None, True),
    ],
    "gossip": [
        ("entry", "npc", "Hunter's news is wood-knowledge: the witch's rain? Real, sometimes, small, follows HER moods not the clouds— watched it happen twice, both times she was apologizing. Don't tell her I said so. And the toy— the little windup one— left a button at my lean-to. Payment, I think, for shooing a pebble. The forest economy is STRANGE and I respect it.",
         [("rain", "Ask about the personal rain.", "rain")], False),
        ("rain", "npc", "A drizzle, her size, ten steps wide, gone in a minute— both times exactly where she stood sighing. Second time she looked RIGHT at it and said 'Tuesday.' It wasn't Tuesday. Weather doesn't know the days. Weather knows the heart. Grandmother said that too. Grandmother said everything first.", None, True),
    ],
}
aldwin_auto1 = [
    ("entry", "npc", "Trail check: shine... old. Hush... birdsong, ordinary. Smell... pine, regret, tea. Conclusion: quarry elsewhere. Sentence remains: close today.", None, True),
]
aldwin_auto2 = [
    ("entry", "npc", "Wind's shifted. Downwind now. Quieter, somehow, than upwind ever is. ...Twelve years and the quiet still surprises me. Note it. Grandmother would.", None, True),
]
aldwin_spec = {
    "id": "aldwin", "name": "Aldwin", "collision": (14, 98), "walk_speed": 105,
    "patrol": 340, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 4, "fight": 4}, "walk_fps": 7, "idle_fps": 1, "fight_fps": 8,
    "traits": {"sociability": 0.35, "diligence": 0.9, "risk_tolerance": 0.6},
    "stats": {"trust": 68.0, "favor": 66.0, "talk_need": 15.0, "curiosity": 45.0},
}

# ============================================================ 20. SHADE
shade_dialog = {
    "casual": [
        ("entry", "npc", "(a figure in grey inclines their head. one hand rises: two fingers, then a flat palm, then the fingers fold slowly, like a moth at rest.)",
         [("interpret1", "Interpret: 'Welcome. Be calm.'", "i1"),
          ("interpret2", "Interpret: 'The moth rides at dawn.'", "i2")], False),
        ("i1", "npc", "(Shade's eyes crinkle— a smile without a mouth. They press a fist softly to their chest. The correct reading. Approval, quiet as folded cloth.)",
         [("more2", "Ask how to say 'thank you.'", "t1")], False),
        ("t1", "npc", "(Shade takes your hand, gently, and taps your palm twice— then closes your fingers over the taps. Held. Kept. They nod once. That's the whole lesson. That's the whole language, sometimes.)", None, True),
        ("i2", "npc", "(A long pause. Shade tilts their head. Then, with great ceremony, they mime a moth flying, landing, and being paid a small wage in crumbs. It is either a correction or a joke. Possibly both. They seem delighted either way.)",
         [("laugh", "Laugh with the ninja.", "laugh")], False),
        ("laugh", "npc", "(Shade silently laughs— shoulders shaking, not one sound. It's somehow louder than laughing. They tap your shoulder twice: ally. You have been promoted.)", None, True),
    ],
    "compliment": [
        ("entry", "npc", "(You compliment the grey figure. They go very still. Then they point at you, at the sky, and spread their hands like something vast. You are, apparently, being compared to a weather event. The good kind.)",
         [("weather", "Accept the weather comparison.", "weather")], False),
        ("weather", "npc", "(Shade bows— a small one, a real one. Then they produce, from somewhere in that grey wardrobe, a single perfect pebble and place it in your hand. It is smooth and dark and warm. There is a tiny carved spiral on it. You will never learn what it means. That's the point.)", None, True),
    ],
    "flirt": [
        ("entry", "npc", "(The grey figure freezes mid-gesture. Slowly, they pull their scarf up— higher, higher, until only the eyes remain. The eyes say a great deal. Most of it is panic. A little of it is not.)",
         [("eyes", "Ask what the eyes are saying.", "eyes")], False),
        ("eyes", "npc", "(Shade mimes: writing on an invisible scroll, sealing it, and launching it into the sea. Then they shrug with their entire body. Translation, as near as anyone can tell: 'my feelings are a message in a bottle, and the sea is large.' Then, very quietly, they point one finger at you and hold it there. For a long time.)", None, True),
    ],
    "insult": [
        ("entry", "npc", "(You insult the grey figure. Nothing happens. The wind moves. Somewhere, a leaf falls. Shade watches the leaf with enormous interest, then points at it, then at your words, then makes the leaf's falling motion with one hand. Your insult, they indicate, was of comparable weight.)",
         [("leaf2", "Own the leaf comparison.", "leaf2")], False),
        ("leaf2", "npc", "(Shade nods slowly— respect, even here. They sweep the invisible leaf-dust of your insult from the air, tidy it into a small invisible pile, and bow over it like a groundskeeper. The matter is settled. The matter is compost. Something will grow from it.)", None, True),
    ],
    "gossip": [
        ("entry", "npc", "(Shade checks left, right, above. Then they mime: holding a bowl, slurping, and pointing urgently toward the yeti's cart. Then they hold up one finger, then mime someone tall, broad, with horns, walking shyly. Then they cover the mime with both hands, like a secret escaping.)",
         [("secret", "Promise to keep the mimes secret.", "secret")], False),
        ("secret", "npc", "(Satisfied, Shade produces two more mimes: the armored knight polishing a dent shaped like a bird, and the duelist practicing a victory speech to a scarecrow. At the scarecrow's expense, Shade mimes tipping over— the scarecrow lost the duel, apparently. They wait. Watching you laugh, or not. Collecting reactions like smooth stones.)", None, True),
    ],
}
shade_auto1 = [
    ("entry", "npc", "(the grey figure practices a new gesture in the dusk: a slow spiral, a closing fist, a held breath of stillness. whatever it means, they seem satisfied. they repeat it once, softer.)", None, True),
]
shade_auto2 = [
    ("entry", "npc", "(Shade stands perfectly still for a long moment— then points at the moon, cups both hands around it, and pockets it. The moon remains in the sky, but you'd swear it dims, flattered.)", None, True),
]
shade_spec = {
    "id": "shade", "name": "Shade", "collision": (13, 108), "walk_speed": 135,
    "patrol": 380, "cell_w": 128, "cell_h": 128,
    "rows": {"idle": 1, "walk": 4}, "walk_fps": 8, "idle_fps": 1,
    "traits": {"sociability": 0.25, "diligence": 0.7, "risk_tolerance": 0.5},
    "stats": {"trust": 70.0, "favor": 72.0, "talk_need": 12.0, "suspicion": 6.0},
}

NPCS_PART2 = [
    (marlow_spec, marlow_dialog, marlow_auto1, marlow_auto2, "neutral"),
    (wobbles_spec, wobbles_dialog, wobbles_auto1, wobbles_auto2, "neutral"),
    (echo_spec, echo_dialog, echo_auto1, echo_auto2, "neutral"),
    (mira_spec, mira_dialog, mira_auto1, mira_auto2, "female"),
    (doe_spec, doe_dialog, doe_auto1, doe_auto2, "female"),
    (nyx_spec, nyx_dialog, nyx_auto1, nyx_auto2, "female"),
    (brunhild_spec, brunhild_dialog, brunhild_auto1, brunhild_auto2, "female"),
    (isolde_spec, isolde_dialog, isolde_auto1, isolde_auto2, "female"),
    (aldwin_spec, aldwin_dialog, aldwin_auto1, aldwin_auto2, "male"),
    (shade_spec, shade_dialog, shade_auto1, shade_auto2, "neutral"),
]


def build_part2():
    out = []
    for spec, dialog, auto1, auto2, gender in NPCS_PART2:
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
    build_part2()
    print("PART2_OK")
