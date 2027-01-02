-- Exercise the Wire command sampler without a running Source session.
return function(env, data)
    local round = env.math.Round
    env.math.Round = function(x)
        return math.floor(x + 0.5)
    end
    local body, jets = {}, {}
    local function write(self, key, value)
        self[key] = value
    end
    body.SetNWInt, body.SetNWFloat = write, write
    for i = 1, 8 do
        jets[i] = {}
    end
    for pattern = 0, 3 ^ 8 - 1 do
        local state = pattern
        for i = 1, 8 do
            jets[i].lastValue = (state % 3 - 1) * 0.25
            state = math.floor(state / 3)
        end
        data.publishJets(body, jets, "COAST")
        for i = 1, 8 do
            local level = jets[i].lastValue
            assert(data.direction(body.v1_firing, i) == level * 4)
            if i <= 4 then
                assert(body["v1_main" .. i] == math.max(0, level))
            else
                assert(body["v1_rcs" .. i] == level)
            end
        end
    end
    for _, jet in ipairs(jets) do
        jet.lastValue = 0
        jet.v1pulse = -0.25
    end
    data.publishJets(body, jets, "FLIP")
    for i = 1, 8 do
        assert(data.direction(body.v1_firing, i) == -1 and jets[i].v1pulse == 0)
    end
    assert(body.v1_main1 == 0 and body.v1_rcs5 == -0.25)
    data.publishJets(body, jets, "FLIP")
    assert(body.v1_firing == 0, "a pulse stayed latched")
    jets[3].lastValue = 0.2
    jets[3].removed = true
    jets[8].lastValue = 0.1
    jets[8].v1pulse = -0.5
    data.publishJets(body, jets, "BRAKE")
    assert(data.direction(body.v1_firing, 3) == 0 and data.direction(body.v1_firing, 8) == -1)
    assert(body.v1_rcs8 == -0.5)
    for _, phase in ipairs({ "READY", "COUNT", "FAULT" }) do
        jets[1].v1pulse = 1
        data.publishJets(body, jets, phase)
        assert(body.v1_firing == 0 and body.v1_rcs8 == 0 and jets[1].v1pulse == 0)
    end
    env.math.Round = round
    print("All 6,561 signed engine combinations, pulse capture, cutoff and missing jets passed.")
end
