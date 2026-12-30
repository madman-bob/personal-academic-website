---
title: Formally Verifying Idle Games
date: 2026-12-30
---

I usually have an idle game running on my second monitor. The [numbers going up](https://youtu.be/iXZX_HAmbTU?t=13) tickles my brain in a good way.

Idle games are a form of [incremental game](https://en.wikipedia.org/wiki/Incremental_game), where the main method of gaining resources is passively, over time. I've played a few idle games over the years, including [Cookie Clicker](https://orteil.dashnet.org/cookieclicker/), [Universal Paperclips](https://www.decisionproblem.com/paperclips/index2.html), [Antimatter Dimensions](https://ivark.github.io/AntimatterDimensions/), [Bitburner](https://bitburner-official.github.io/bitburner-src/), and [Kittens Game](https://kittensgame.com/web/).

I think formal verification could be useful for the development of idle games. Most idle games have something called "offline progression", where it continues to make progress even when closed. Optimizing offline progression tends to be a fiddly maths problem, with lots of opportunities for mistakes. By formally verifying our optimization, we can be confident it's correct.

In this post I describe offline progression, and formally verify an optimization of a toy offline progression system. I'm aiming this post for established programmers, though not necessarily familiar with formal verification techniques. It'll help if you're familiar with Haskell-like syntax, but you can skip the code snippets if not.

# Offline Progression Systems

As you make progress in an idle game just by leaving running, you're incentivized to leave the game open at all times, even when you wouldn't otherwise have your computer running. This isn't great for a number of reasons --- energy efficiency, wear and tear on your machine, not restarting to install updates, mental health of the player.

So most idle games have some form of offline progression. They quickly simulate what *would* have happened in the missing time, the next time you start up the game. But simulating hours/days of progress in a few seconds is computationally expensive, and different games have different approaches to optimizing this.

In Cookie Clicker, there are two currencies you gain with time --- cookies and sugar lumps. Without player intervention, these both increase at a constant rate, so calculating offline progression is simple. That said, offline progression for cookies is a late game unlock, and it deliberately produces a fraction of the real rate. This rate caps out at 80% after all the relevant unlocks, so leaving the game running is still more efficient, if by not as much. Other time-based mechanics are frozen during offline time.

In Antimatter Dimensions, you gain many currencies with time, and the growth of earlier currencies depends on later ones. This makes offline progression more complex, though still calculable with polynomials. But they instead approximate offline progression with linear interpolation, with a large step size, for simplicity. This takes a few seconds when you start the game up. Most of the time, this results in an under-approximation, but apparently can result in over-approximation [when combined with some mechanics](https://antimatter-dimensions.fandom.com/wiki/Offline_Progress).

Bitburner allows players to write their own automation scripts, making offline progression very hard to simulate. Instead, you build up "bonus time" while offline, which is consumed to make various mechanics run faster. Multiple mechanics have their own bonus times, which are interestingly consumed at different rates. This inconsistency can be abused to get *more* money than if you'd left the game open.

Similar to Bitburner, Kittens Game has "temporal flux", which builds up while offline, and is consumed to make the game run with a faster tick rate.

For completeness, I'll note that Universal Paperclips does not have offline progression. It's a short enough game that it doesn't need one --- you should finish it before that becomes a concern.

# Dependent Types in Idle Games

I'm also a fan of dependent types. I've been working in [Idris 2](https://idris-lang.org/Idris2/) for the past few years, a dependently-typed programming language, so that's what I'll use in this post. But you can do the same thing in any dependently-typed language, such as [Lean 4](https://lean-lang.org/), [Rocq](https://rocq-prover.org/), and [Agda](https://agda.readthedocs.io/en/latest/index.html). We can use dependent types for formal verification, interleaving programs and proofs.

So how can dependent types be used for idle games?

Well, if an idle game's offline progression is worse than leaving it open, then this incentivises players to leave the game open. If offline progression is better than leaving the game open, then this incentivises players to leave the game closed.

So the only option without perverse incentives is for offline progression to be *exactly* the same as leaving the game open. So we need a "catch-up" function, that simulates what would have happened while the game was closed.

But running hours/days worth of simulation naïvely when the game opens takes a long time. So optimizations are necessary. But optimizations are complex, making it easy to make mistakes.

Enter formal verification. We write two catch-up functions --- a naïve catch-up, which takes a while to run, but is obviously correct; and an optimized catch-up, which is fast, but more complex. We then formally verify that the two functions produce the same output for the same input. This means that our optimized catch-up function is both fast, and correct.

With interactive proving techniques, we can even use a partially implemented proof of correctness to inform the implementation a partially implemented optimized catch-up.

# Formally Verified Linear Idle Game

To demonstrate a proof-of-concept, in this section I'll formally verify an optimized catch-up function for a very simple idle game.

For our minimal idle game, we will take inspiration from Cookie Clicker, and have two stats: Cookies, and Grandmas. Each Grandma makes 1 Cookie per game tick, and the number of Grandmas can only change with user interaction.

We represent our game state in Idris 2 as a record, with Cookies and Grandmas represented by natural numbers `Nat`.

```{.idr .hide}
import Data.Nat
import System.Clock
import Syntax.PreorderReasoning

%default total
```

```idr
record GameState where
    constructor MkGameState
    cookies : Nat
    grandmas : Nat
```

Each tick the game is idle, the number of Cookies is increased by the number of Grandmas. We represent this by the function `step`, which takes the old game state as an argument, and returns the new game state.

```idr
step : GameState -> GameState
step (MkGameState c g) = MkGameState (g + c) g
```

The naïve implementation of our catch-up function is then to repeatedly apply this `step` function, as many times as necessary.

```idr
naiveCatchUp : Nat -> GameState -> GameState
naiveCatchUp 0 s = s
naiveCatchUp (S n) s = step (naiveCatchUp n s)
```

For our optimized catch-up function, we do some maths. If we start with $c$ Cookies and $g$ Grandmas, and each step increases the number of Cookies by $g$, then after $n$ steps we have $n \times g + c$ Cookies.

```idr
optimizedCatchUp : Nat -> GameState -> GameState
optimizedCatchUp n (MkGameState c g) = MkGameState (n * g + c) g
```

In a simple example such as this, we can eyeball these two functions to tell that they're the same. But in more complex examples, we it's not as obvious.

So let's formally verify our `optimizedCatchUp` function is correct.

To do this, we will use the following functions from the Idris 2 standard library:

- Reflexivity of equality `Refl` --- A proof $x = x$, that $x$ is equal to itself.
- Transitivity of equality `trans` --- Given proofs that $x = y$ and $y = z$, returns a proof that $x = z$.
- Congruence of equality `cong` --- Given a proof that $x = y$, returns a proof that $f(x) = f(y)$.
- Associativity of addition `plusAssociative` --- A proof that $x + (y + z) = (x + y) + z$.

We prove our two catch-up functions are equivalent in `optimizedCatchUpCorrect`. This is a function which takes a number of steps $n$, and a game state $s$, and returns a proof that our two catch-up functions applied with these values gives the same resultant game state. I wrote this proof with Idris 2's interactive editing tools. Such a proof tends to be compact, but difficult to read.

```idr
optimizedCatchUpCorrect : (n : Nat) -> (s : GameState) ->
                          naiveCatchUp n s = optimizedCatchUp n s
optimizedCatchUpCorrect 0 (MkGameState c g) = Refl
optimizedCatchUpCorrect (S n) (MkGameState c g) = trans
    (cong step (optimizedCatchUpCorrect n (MkGameState c g)))
    (cong (\c => MkGameState c g) (plusAssociative g (n * g) c))
```

We pattern match on the number of steps $n$, and use a recursive call in the successor case. This corresponds to induction on the number of steps.

In the base case, we want $c = 0 * g + c$. By the definitions of $+$ and $\times$, the RHS reduces to $c$, the same as the LHS, so our proof is simply `Refl`.

In the step case, we are given that the number of Cookies after $n$ steps if $n \times g + c$, and want to show that the number of Cookies after $n + 1$ steps is $(n + 1) \times g + c$. So we apply `step` to each representation of the game state, and then rearrange the number of Cookies from $g + (n \times g + c)$ to $(n + 1) \times g + c$. Try to match that explanation with the last three lines of the `optimizedCathUpCorrect` definition.

This proof is difficult to read, as we only say how we prove the intermediate results, and not what the intermediate results actually are. Mathematically, we would state where each step takes us, proving it more like:
$$
\begin{align*}
& \mathrm{naiveCatchUp\ (n + 1)\ (c, g)} \\
=\ & \mathrm{step\ (naiveCatchUp\ n\ (c, g))} && \text{By definition of }\mathrm{naiveCatchUp} \\
=\ & \mathrm{step\ (n \times g + c, g)} && \text{By induction} \\
=\ & \mathrm{(g + (n \times g + c), g)} && \text{By definition of }\mathrm{step} \\
=\ & \mathrm{((n + 1) \times g + c, g)} && \text{Properties of }+\text{ and }* \\
=\ & \mathrm{optimizedCatchUp\ (n + 1)\ (c, g)} && \text{By definition of }\mathrm{optimizedCatchUp} \\
\end{align*}
$$

The [Preorder Reasoning](https://github.com/idris-lang/Idris2/blob/main/libs/base/Syntax/PreorderReasoning.idr) library aims to capture this style of proof. We prove equivalence of our two catch-up functions again in `optimizedCatchUpCorrect'`, this time using the Preorder Reasoning library. This proof is more verbose, but more readable.

```idr
optimizedCatchUpCorrect' : (n : Nat) -> (s : GameState) ->
                           naiveCatchUp n s = optimizedCatchUp n s
optimizedCatchUpCorrect' 0 (MkGameState c g) = Refl
optimizedCatchUpCorrect' (S n) (MkGameState c g) = Calc $
    |~ naiveCatchUp (S n) (MkGameState c g)
    ~~ step (naiveCatchUp n (MkGameState c g))  ...(Refl)
    ~~ step (MkGameState (n * g + c) g)         ...(cong step (optimizedCatchUpCorrect n (MkGameState c g)))
    ~~ MkGameState (g + (n * g + c)) g          ...(Refl)
    ~~ MkGameState ((S n) * g + c) g            ...(cong (\c => MkGameState c g) (plusAssociative g (n * g) c))
    ~~ optimizedCatchUp (S n) (MkGameState c g) ...(Refl)
```

The inductive case of `optimizedCatchUpCorrect'` closely matches the mathematical version. It uses slightly different surrounding syntax, and formal proofs of each step to the side, instead of informal.

# Measuring Performance

We've proved our two catch-up functions behave the same, but is our "optimized" version actually faster? If so, by how much?

Each step of our naïve catch-up function performs a single addition, for a total of $n$ additions over $n$ steps. Our optimized version performs a single addition and a single multiplication, regardless of the number of steps. Provided our multiplication isn't wildly inefficient, this means that our optimized version will perform better after a couple of steps.

More concretely, we will now compare the performance of these two catch-up functions on a simple, but plausible, benchmark.

Suppose that our game runs at $1$ tick/second, and that we start with $5$ Cookies and $10$ Grandmas. We then turn off our computer, get a good $8$ hours ($= 28,800$ seconds) sleep, and turn it on again. How long does each catch-up function take to run?

In the following code snippet, we define a couple of utility functions: a way to print game states, and a way to time an `IO` operation.

```idr
Show GameState where
    show (MkGameState c g) = "\{show c} Cookies, \{show g} Grandmas"

logTime : IO () -> IO ()
logTime x = do
    startTime <- clockTime Monotonic
    x
    endTime <- clockTime Monotonic
    printLn (timeDifference endTime startTime)
```

In `main`, we call our two catch-up functions with the same initial state, and number of steps.

```idr
main : IO ()
main = do
    let s = MkGameState 5 10
    let n = 28_800
    logTime (printLn (naiveCatchUp n s))
    logTime (printLn (optimizedCatchUp n s))
```

Our two catch-up functions give the same number of resultant Cookies and Grandmas. As we've already proved that, we'd be in big trouble if they didn't. Also unsurprisingly, our optimized catch-up function is faster than the naïve one. In this run, our naïve and optimized functions come in at 400 microseconds vs. 7 microseconds, respectively.

```
288005 Cookies, 10 Grandmas
duration: 0s 422900ns
288005 Cookies, 10 Grandmas
duration: 0s 7300ns
```

In absolute terms, these are both effectively instant. Both catch-up functions coming in at under a millisecond is more than good enough for an idle game. But it's worth remembering that this is a very simple example, and that the relative difference is significant. In a more realistic idle game, I fully expect this difference to be not just noticeable, but notable.
