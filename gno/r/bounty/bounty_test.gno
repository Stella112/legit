package bounty

import (
	"chain"
	"chain/banker"
	"testing"

	"gno.land/p/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/codeproof/v1"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/core/v1"
	"gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/registry/v1"
)

const self = "gno.land/r/g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m/legit/bounty/v1"

var (
	adminAddr = address("g1ktlhgfn5rs6g3knqettqdyufjv3d8f376ful4m")
	maker     = testutils.TestAddress("maker")
	prov      = testutils.TestAddress("provider")
	regu      = testutils.TestAddress("regulator")
	ade       = testutils.TestAddress("ade")
	bola      = testutils.TestAddress("bola")
	finder    = testutils.TestAddress("finder")
	thief     = testutils.TestAddress("thief")
)

func vecOf(i int) vec {
	for _, v := range vectors {
		if v.batch == "VEC-7" && v.index == i {
			return v
		}
	}
	panic("no vector")
}

func bal(a address) int64 { return banker.NewReadonlyBanker().GetCoins(a).AmountOf("ugnot") }

func deposit(cur realm, from address, amt int64) {
	c := chain.Coins{{"ugnot", amt}}
	testing.IssueCoins(from, c)
	testing.SetOriginSend(c)
	banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(from, chain.PackageAddress(self), c)
}

func commitOf(i int, who address) string { return codeproof.Commit(vecOf(i).code, string(who), "n") }

func TestA0Setup(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(adminAddr))
	registry.AddIssuer(cross(cur), maker, "Sample Pharma Ltd", registry.KindMaker, "")
	registry.AddIssuer(cross(cur), prov, "Sproxil-demo", registry.KindProvider, "")
	registry.AddIssuer(cross(cur), regu, "Sample Regulator", registry.KindRegulator, "")
	testing.SetRealm(testing.NewUserRealm(maker))
	registry.AddOutlet(cross(cur), ade, "Ade Pharmacy", "oshodi", registry.OutletKindOutlet)
	registry.AddOutlet(cross(cur), bola, "Bola Chemists", "oshodi", registry.OutletKindOutlet)
	core.RegisterBatch(cross(cur), "VEC-7", "medicine", "X", prov, 20991231, vecOf(0).root, 7)
	for i := 0; i < 5; i++ { // packs 0-3 cloned, pack 4 sold once
		testing.SetRealm(testing.NewUserRealm(ade))
		core.Sell(cross(cur), "VEC-7", i, vecOf(i).h, vecOf(i).proof)
		if i < 4 {
			testing.SetRealm(testing.NewUserRealm(bola))
			core.Sell(cross(cur), "VEC-7", i, vecOf(i).h, vecOf(i).proof)
		}
	}
}

func TestFunding(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(finder))
	testing.SetOriginSend(chain.Coins{{"ugnot", 1000}})
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Fund(cross(cur), 100, 300) })
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/x"))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { Fund(cross(cur), 100, 300) })
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_TERMS", func() { Fund(cross(cur), 100, 99) })
	deposit(cur, maker, 1000)
	Fund(cross(cur), 100, 300) // cap: three packs per batch
	uassert.Equal(t, "balance=1000|reserved=0|reward=100|batchCap=300", Pool(maker))
	uassert.AbortsWithMessage(t, cur, "legit: TOO_EARLY", func() { Withdraw(cross(cur), 1) })
}

// The runner resets bank balances between tests but keeps realm state, so each test
// re-issues the coins the books say the realm holds.
func TestClaimFlow(cur realm, t *testing.T) {
	testing.IssueCoins(chain.PackageAddress(self), chain.Coins{{"ugnot", 1000}})
	testing.SetRealm(testing.NewUserRealm(finder))
	uassert.AbortsWithMessage(t, cur, "legit: NO_COMMIT", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") })
	CommitClaim(cross(cur), commitOf(0, finder))
	uassert.AbortsWithMessage(t, cur, "legit: TOO_EARLY", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") })

	// involved parties can never claim: maker, outlets, provider, regulator
	for _, who := range []address{maker, ade, bola, prov, regu, adminAddr} {
		testing.SetRealm(testing.NewUserRealm(who))
		CommitClaim(cross(cur), commitOf(0, who))
	}
	testing.SkipHeights(1)
	for _, who := range []address{maker, ade, bola, prov, regu, adminAddr} {
		testing.SetRealm(testing.NewUserRealm(who))
		uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") })
	}

	// front-run: the thief copies the code and the commitment, but it binds the finder
	testing.SetRealm(testing.NewUserRealm(thief))
	CommitClaim(cross(cur), commitOf(0, finder))
	testing.SkipHeights(1)
	testing.SetRealm(testing.NewUserRealm(thief))
	uassert.AbortsWithMessage(t, cur, "legit: NO_COMMIT", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") })

	testing.SetRealm(testing.NewUserRealm(finder))
	id := RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n")
	uassert.Equal(t, "balance=900|reserved=100|reward=100|batchCap=300", Pool(maker))
	uassert.AbortsWithMessage(t, cur, "legit: NO_COMMIT", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") }) // replay

	// one claim per pack, even with a fresh valid commitment
	testing.SetRealm(testing.NewUserRealm(thief))
	CommitClaim(cross(cur), commitOf(0, thief))
	testing.SkipHeights(1)
	testing.SetRealm(testing.NewUserRealm(thief))
	uassert.AbortsWithMessage(t, cur, "legit: ALREADY_CLAIMED", func() { RevealClaim(cross(cur), "VEC-7", 0, vecOf(0).code, "n") })

	// the maker and the claimer cannot approve; the regulator pays exactly once
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApproveClaim(cross(cur), id) })
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { RejectClaim(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(finder))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { ApproveClaim(cross(cur), id) })
	testing.SetRealm(testing.NewUserRealm(regu))
	ApproveClaim(cross(cur), id)
	uassert.Equal(t, int64(100), bal(finder))
	uassert.AbortsWithMessage(t, cur, "legit: NOT_PENDING", func() { ApproveClaim(cross(cur), id) }) // double payout
	uassert.Equal(t, "balance=900|reserved=0|reward=100|batchCap=300", Pool(maker))
}

func TestLimitsAndEvidence(cur realm, t *testing.T) {
	testing.IssueCoins(chain.PackageAddress(self), chain.Coins{{"ugnot", 900}})
	testing.SetRealm(testing.NewUserRealm(finder))
	for _, i := range []int{1, 2, 3, 4} {
		CommitClaim(cross(cur), commitOf(i, finder))
	}
	testing.SkipHeights(1)
	testing.SetRealm(testing.NewUserRealm(finder))
	uassert.AbortsWithMessage(t, cur, "legit: NO_CLONE", func() { RevealClaim(cross(cur), "VEC-7", 4, vecOf(4).code, "n") })
	uassert.AbortsWithMessage(t, cur, "legit: BAD_CODE", func() { RevealClaim(cross(cur), "VEC-7", 1, vecOf(2).code, "n") })
	c1 := RevealClaim(cross(cur), "VEC-7", 1, vecOf(1).code, "n")
	RevealClaim(cross(cur), "VEC-7", 2, vecOf(2).code, "n")
	uassert.AbortsWithMessage(t, cur, "legit: BATCH_CAP", func() { RevealClaim(cross(cur), "VEC-7", 3, vecOf(3).code, "n") })
	// a rejection frees the cap and the funds
	testing.SetRealm(testing.NewUserRealm(regu))
	RejectClaim(cross(cur), c1)
	uassert.Equal(t, "rejected", ClaimStatus(c1))
	testing.SetRealm(testing.NewUserRealm(finder))
	c3 := RevealClaim(cross(cur), "VEC-7", 3, vecOf(3).code, "n")

	// withdraw: after the delay, never touching reserved funds
	testing.SkipHeights(withdrawDelay / 5)
	testing.SetRealm(testing.NewUserRealm(maker))
	uassert.Equal(t, "balance=700|reserved=200|reward=100|batchCap=300", Pool(maker))
	uassert.AbortsWithMessage(t, cur, "legit: BAD_AMOUNT", func() { Withdraw(cross(cur), 701) })
	before := bal(maker)
	Withdraw(cross(cur), 700)
	uassert.Equal(t, before+700, bal(maker))
	// the maker can clear a claim nobody reviewed, only after 30 days
	uassert.AbortsWithMessage(t, cur, "legit: NOT_ALLOWED", func() { RejectClaim(cross(cur), c3) })
	testing.SkipHeights(reviewWindow / 5)
	testing.SetRealm(testing.NewUserRealm(maker))
	RejectClaim(cross(cur), c3)
	uassert.Equal(t, "balance=100|reserved=100|reward=100|batchCap=300", Pool(maker))
	// solvency: the realm holds exactly what the books say
	uassert.Equal(t, int64(200), bal(chain.PackageAddress(self)))
	uassert.True(t, len(Render("")) > 50)
	uassert.Equal(t, "404", Render("x"))
}

func TestStaleCommit(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(thief))
	CommitClaim(cross(cur), commitOf(3, thief))
	testing.SkipHeights(commitWindow + 1)
	testing.SetRealm(testing.NewUserRealm(thief))
	uassert.AbortsWithMessage(t, cur, "legit: COMMIT_EXPIRED", func() { RevealClaim(cross(cur), "VEC-7", 3, vecOf(3).code, "n") })
}
