# Periodic-Review (s,S) Inventory Example

## Problem definition

This example considers a single-item periodic-review inventory system with
full backlogging and stochastic demand and replenishment lead times. A policy
is specified by

$$
\theta=(s,Q), \qquad S=s+Q,
$$

where an order raises the inventory position to the target level $S$ when
the reorder condition is met.

## Decision space

The decisions are integer-valued:

$$
900 \le s \le 1250, \qquad 1 \le Q \le 500.
$$

The actual replenishment quantity is state dependent and is not generally
equal to the policy parameter $Q$.

## Fixed parameters

One simulation replication contains $N=30000$ measured periods. Demand is
IID exponential with mean 100,

$$
D_n \sim \operatorname{Exponential}(100),
$$

and order lead times are IID Poisson with mean 6,

$$
L_i \sim \operatorname{Poisson}(6).
$$

The implementation treats the demand and lead-time sequences as mutually
independent. The cost parameters are holding rate $h=1$, fixed ordering
cost $K=36$, and variable ordering cost $u=2$ per unit ordered.

## Event chronology

In each period $n$:

1. all replenishment orders due in period $n$ are received;
2. demand $D_n$ is observed;
3. inventory and newly unmet demand are updated;
4. inventory position is evaluated, including every outstanding order;
5. a replenishment order is placed when the reorder condition is met;
6. period holding and ordering costs are recorded.

Multiple orders may arrive in the same period. Order crossing is permitted.

## Inventory equations

Let $R_n$ be the total quantity received at the beginning of period $n$.
The inventory level before demand and after demand are

$$
V_n=W_{n-1}+R_n,
\qquad
W_n=V_n-D_n.
$$

Newly unmet demand is

$$
Y_n=\max\{D_n-\max(V_n,0),0\}.
$$

This definition does not count backlog inherited from an earlier period as
new unmet demand. If $O_n$ is the total quantity still outstanding after
beginning-of-period receipts and before a new order, the inventory position is

$$
I_n=W_n+O_n.
$$

Orders scheduled beyond the measured horizon remain included in $O_n$
while they are outstanding.

## Replenishment rule

The order quantity is

$$
q_n =
\begin{cases}
S-I_n, & I_n \le s,\\
0, & I_n > s.
\end{cases}
$$

An order placed in period $n$ with lead time $L_i$ arrives at the
beginning of period

$$
A_i=n+L_i+1.
$$

Consequently, a zero lead time produces a receipt at the beginning of the
next period, never in the placement period.

## Cost response

The period cost is

$$
C_n=h\max(W_n,0)+K\mathbf{1}\{q_n>0\}+u q_n.
$$

There is no explicit backlog penalty. The replication-level cost response is

$$
TC_N=\frac{1}{N}\sum_{n=1}^{N} C_n.
$$

## Service response

The demand-weighted unmet-demand response is

$$
\delta_N=\frac{\sum_{n=1}^{N}Y_n}{\sum_{n=1}^{N}D_n}.
$$

It is not the fraction of periods with negative inventory.

## Stochastic optimization formulation

The intended stochastic program is

$$
\min_{s,Q}\; \mathbb{E}[TC_N(\theta)]
$$

subject to

$$
\mathbb{E}[\delta_N(\theta)] \le 0.10,
$$

with the integer decision domain defined above and $S=s+Q$. The
implemented point-estimate feasibility rule classifies a candidate as
estimated feasible when the Monte Carlo estimate of
$\delta_N(\theta)-0.10$ is nonpositive. This finite-sample classification
does not establish exact feasibility or optimality.

## Initialization and finite-horizon conventions

The initial inventory level is $W_0=S$, with no initial backlog and no
outstanding orders. There is no initial procurement charge. All 30000 periods
are measured; no warm-up observations are removed. There is no terminal
salvage value, backlog charge, clearing period, or other terminal adjustment.

The simulation is a finite-horizon replication of an infinite-horizon
inventory model.

## Reproducibility

Each replication receives a controlled `RandStream`. Every demand draw and
every lead-time draw is taken from that stream in event order. A demand is
drawn in every period, while a lead time is drawn only when an order is
placed. The simulator does not use or reseed MATLAB's global random stream.

## Literature relationship and implementation limitations

The published-reference workflow uses policies and descriptive reference
values reported by Kleijnen, J.P.C., van Beers, W.C.M., and van Nieuwenhuyse,
I. (2010), "Constrained optimization in expensive simulation: Novel
approach", *European Journal of Operational Research*, 202, 164--174,
[doi:10.1016/j.ejor.2009.05.002](https://doi.org/10.1016/j.ejor.2009.05.002).
See the [inventorySS README](README.md) for the implemented workflows and
their evidence boundaries.

The example implements the mathematical event chronology described above in
native MATLAB. It does not claim code-level, implementation, or exact
execution identity with unavailable original Arena model code, event-calendar
details, or random-number streams.
