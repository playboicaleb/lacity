import copy, json, unittest
from gestionar import CAT, apply, render, song, validate

class Radio(unittest.TestCase):
    def setUp(self):
        self.c=json.loads(CAT.read_text())
    def test_catalog(self):
        validate(self.c)
        self.assertTrue(len(self.c["stations"])>=1)
    def test_hide_restore_move(self):
        first=self.c["stations"][0]; s=copy.deepcopy(first["songs"][0]); a=s["audio"]
        s["enabled"]=False
        apply(self.c,{"action":"upsert","old":a,"station":first["name"],"song":s})
        self.assertNotIn(a,render(self.c))
        s["enabled"]=True
        apply(self.c,{"action":"upsert","old":a,"station":self.c["stations"][1]["name"],"song":s})
        self.assertIn(a,render(self.c))
        self.assertEqual(self.c["stations"][1]["songs"][-1]["audio"],a)
    def test_trim(self):
        s={"track":"Test","audio":"rbxassetid://123","duration":20,"startAt":5,"endAt":12}
        self.assertEqual(song(s)["endAt"],12)
        with self.assertRaises(ValueError): song(dict(s,endAt=4))
    def test_duplicate(self):
        s=self.c["stations"][0]["songs"][0]
        with self.assertRaises(ValueError):
            apply(self.c,{"action":"upsert","station":self.c["stations"][1]["name"],"song":s})
    def test_upload_result(self):
        p={"action":"upsert","station":self.c["stations"][0]["name"],"source":"radio/test.mp3",
           "song":{"track":"Test","audio":"","duration":0}}
        apply(self.c,p,"rbxassetid://99999999999999999998")
        self.assertIn("99999999999999999998",render(self.c))
    def test_new_station_with_song(self):
        p={"action":"upsert","station":"NEW FM","createStation":True,"song":{"track":"Test","audio":"rbxassetid://99999999999999999997","duration":25}}
        apply(self.c,p)
        self.assertEqual(self.c["stations"][-1]["name"],"NEW FM")
        self.assertIn("99999999999999999997",render(self.c))
    def test_publish_empty_without_audio(self):
        before=sum(len(s["songs"]) for s in self.c["stations"])
        apply(self.c,{"action":"station","name":"EMPTY FM"})
        self.assertEqual(self.c["stations"][-1],{"name":"EMPTY FM","songs":[]})
        self.assertEqual(sum(len(s["songs"]) for s in self.c["stations"]),before)
        self.assertIn("songs = {},",render(self.c))
    def test_artist_visibility_preserves_individual_state_and_new_tracks(self):
        self.c={"volume":0.42,"stations":[{"name":"Test FM","songs":[
            {"track":"A","artist":"Young Caleb","audio":"rbxassetid://101","duration":20,"gain":2.2,"startAt":2,"enabled":True},
            {"track":"B","artist":"young caleb","audio":"rbxassetid://102","duration":20,"enabled":False},
            {"track":"C","artist":"Other","audio":"rbxassetid://103","duration":20,"enabled":True}]}]}
        original=copy.deepcopy(self.c["stations"])
        initial=render(self.c)
        apply(self.c,{"action":"artist_visibility","artist":"Young Caleb","hidden":True})
        self.assertEqual(self.c["stations"],original)
        self.assertNotIn("rbxassetid://101",render(self.c))
        self.assertIn("rbxassetid://103",render(self.c))
        apply(self.c,{"action":"artist_visibility","artist":"young caleb","hidden":False})
        self.assertEqual(render(self.c),initial)
        self.assertNotIn("rbxassetid://102",render(self.c))
        apply(self.c,{"action":"artist_visibility","artist":"Young Caleb","hidden":True})
        apply(self.c,{"action":"upsert","station":"Test FM","song":{"track":"New","artist":"Young Caleb","audio":"rbxassetid://104","duration":20}})
        self.assertNotIn("rbxassetid://104",render(self.c))
        apply(self.c,{"action":"artist_visibility","artist":"Young Caleb","hidden":False})
        self.assertIn("rbxassetid://104",render(self.c))
        with self.assertRaises(ValueError): apply(self.c,{"action":"artist_visibility","artist":"Young Caleb","hidden":"false"})
    def test_station_and_volume(self):
        apply(self.c,{"action":"station","name":"NEW FM"})
        self.assertIn("songs = {},",render(self.c))
        apply(self.c,{"action":"volume","volume":0.8})
        self.assertIn("Dial.VOLUME = 0.8",render(self.c))

if __name__=="__main__": unittest.main()
