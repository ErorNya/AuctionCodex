"""Edges of the market maths that no other test pinned: the price level a lot has to beat, the
chances of very many units, and how fast the long price follows new days."""

import unittest

from test_addon import run


class PriceLevelTests(unittest.TestCase):
    def test_units_that_sell_within_the_hour_are_passed_exactly_at_the_limit(self):
        # 24 units a day sold at the next price: one unit sells within the hour, two do not.
        run('''local M=ForeverFlip.Market
        local b={};M.bucketAdd(b,200,24)
        local h={sales={pairs=4,hours=20,b=b,bl={}}}
        assert(M.lotDemand(h,120).perDay==24, M.lotDemand(h,120).perDay)
        local level,below=M.priceLevel(h,{{unit=100,qty=1},{unit=120,qty=5}})
        assert(level==120 and below==1, level)
        level,below=M.priceLevel(h,{{unit=100,qty=2},{unit=120,qty=5}})
        assert(level==100 and below==0, level)''')


class SaleChanceTests(unittest.TestCase):
    def test_the_normal_tail_of_many_units_has_the_negative_binomial_spread(self):
        # Past M.CHANCE_TERMS units the chances come from a normal curve: its spread must be the
        # negative binomial's (mean / p), not a Poisson's (mean), or two spreads up reads as 0.3%.
        run('''local M=ForeverFlip.Market
        local sold,hours,t=30000,96,96
        local shape=sold+0.5
        local exposure,days=(hours+M.PRIOR_HOURS)/24,t/24
        local p=exposure/(exposure+days)
        local mean=shape*(1-p)/p
        local sd=math.sqrt(mean/p)
        assert(mean>M.CHANCE_TERMS)
        local tail=M.saleChances(sold,hours,t)
        assert(math.abs(tail(math.floor(mean+0.5))-0.5)<0.02, tail(math.floor(mean+0.5)))
        local two=tail(math.floor(mean+2*sd+0.5))
        assert(two>0.015 and two<0.03, two)''')


class LongPriceTests(unittest.TestCase):
    def test_the_long_price_moves_by_its_half_life(self):
        run('''local M=ForeverFlip.Market
        local day=86400
        local h={days={},lp=100,lpAt=0}
        M.recordLong(h,200,60*day,0) -- two half-lives: three quarters of the way
        assert(math.abs(h.lp-175)<0.01, h.lp)
        h={days={},lp=100,lpAt=0}
        M.recordLong(h,200,day,0) -- a day: a little over 2%
        assert(h.lp>102 and h.lp<103, h.lp)''')


if __name__ == "__main__":
    unittest.main()
