// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title SHADOW - ShadowSwap Governance Token
/// @notice ERC20 token with governance features for ShadowSwap protocol
contract ShadowToken {
    string public constant name = "ShadowSwap Governance";
    string public constant symbol = "SHADOW";
    uint8 public constant decimals = 18;
    uint256 public totalSupply;
    
    // Token distribution
    uint256 public constant MAX_SUPPLY = 100_000_000 * 10**18; // 100M tokens
    uint256 public constant TEAM_ALLOCATION = 15_000_000 * 10**18; // 15%
    uint256 public constant TREASURY_ALLOCATION = 20_000_000 * 10**18; // 20%
    uint256 public constant LIQUIDITY_MINING = 40_000_000 * 10**18; // 40%
    uint256 public constant COMMUNITY_AIRDROP = 10_000_000 * 10**18; // 10%
    uint256 public constant INVESTORS = 15_000_000 * 10**18; // 15%

    // Vesting
    uint256 public constant VESTING_DURATION = 365 days * 2; // 2 years
    uint256 public vestingStart;
    
    // Governance
    uint256 public proposalCount;
    uint256 public constant PROPOSAL_THRESHOLD = 100_000 * 10**18; // 100k tokens to propose
    uint256 public constant VOTING_PERIOD = 3 days;
    uint256 public constant QUORUM = 4_000_000 * 10**18; // 4% of max supply

    address public owner;
    address public treasury;
    address public liquidityMiningContract;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public vestingAmount;
    mapping(address => uint256) public vestedClaimed;
    
    // Governance
    mapping(uint256 => Proposal) public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;

    struct Proposal {
        uint256 id;
        address proposer;
        string description;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 startTime;
        uint256 endTime;
        bool executed;
        bytes callData;
        address target;
    }

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);
    event ProposalCreated(uint256 indexed proposalId, address proposer, string description);
    event Voted(uint256 indexed proposalId, address voter, bool support, uint256 votes);
    event ProposalExecuted(uint256 indexed proposalId);
    event TokensVested(address indexed beneficiary, uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    constructor(address _treasury) {
        owner = msg.sender;
        treasury = _treasury;
        vestingStart = block.timestamp;

        // Initial distribution
        _mint(treasury, TREASURY_ALLOCATION);
        _mint(msg.sender, COMMUNITY_AIRDROP); // For initial airdrop
    }

    // ============ ERC20 FUNCTIONS ============

    function transfer(address to, uint256 amount) external returns (bool) {
        return _transfer(msg.sender, to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");
        allowance[from][msg.sender] -= amount;
        return _transfer(from, to, amount);
    }

    function _transfer(address from, address to, uint256 amount) internal returns (bool) {
        require(balanceOf[from] >= amount, "Insufficient balance");
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }

    function _mint(address to, uint256 amount) internal {
        require(totalSupply + amount <= MAX_SUPPLY, "Exceeds max supply");
        totalSupply += amount;
        balanceOf[to] += amount;
        emit Transfer(address(0), to, amount);
    }

    // ============ VESTING ============

    function setupVesting(address beneficiary, uint256 amount) external onlyOwner {
        require(vestingAmount[beneficiary] == 0, "Already vesting");
        vestingAmount[beneficiary] = amount;
        _mint(address(this), amount);
    }

    function claimVested() external {
        uint256 vested = getVestedAmount(msg.sender);
        uint256 claimable = vested - vestedClaimed[msg.sender];
        require(claimable > 0, "Nothing to claim");
        
        vestedClaimed[msg.sender] = vested;
        _transfer(address(this), msg.sender, claimable);
        emit TokensVested(msg.sender, claimable);
    }

    function getVestedAmount(address beneficiary) public view returns (uint256) {
        uint256 total = vestingAmount[beneficiary];
        if (total == 0) return 0;
        
        uint256 elapsed = block.timestamp - vestingStart;
        if (elapsed >= VESTING_DURATION) {
            return total;
        }
        return (total * elapsed) / VESTING_DURATION;
    }

    // ============ GOVERNANCE ============

    function propose(
        string calldata description,
        address target,
        bytes calldata callData
    ) external returns (uint256) {
        require(balanceOf[msg.sender] >= PROPOSAL_THRESHOLD, "Below threshold");
        
        uint256 proposalId = proposalCount++;
        
        proposals[proposalId] = Proposal({
            id: proposalId,
            proposer: msg.sender,
            description: description,
            forVotes: 0,
            againstVotes: 0,
            startTime: block.timestamp,
            endTime: block.timestamp + VOTING_PERIOD,
            executed: false,
            callData: callData,
            target: target
        });

        emit ProposalCreated(proposalId, msg.sender, description);
        return proposalId;
    }

    function vote(uint256 proposalId, bool support) external {
        Proposal storage proposal = proposals[proposalId];
        require(block.timestamp < proposal.endTime, "Voting ended");
        require(!hasVoted[proposalId][msg.sender], "Already voted");
        
        uint256 votes = balanceOf[msg.sender];
        require(votes > 0, "No voting power");
        
        hasVoted[proposalId][msg.sender] = true;
        
        if (support) {
            proposal.forVotes += votes;
        } else {
            proposal.againstVotes += votes;
        }

        emit Voted(proposalId, msg.sender, support, votes);
    }

    function executeProposal(uint256 proposalId) external {
        Proposal storage proposal = proposals[proposalId];
        require(block.timestamp > proposal.endTime, "Voting not ended");
        require(!proposal.executed, "Already executed");
        require(proposal.forVotes > proposal.againstVotes, "Proposal rejected");
        require(proposal.forVotes >= QUORUM, "Quorum not reached");
        
        proposal.executed = true;
        
        if (proposal.target != address(0)) {
            (bool success,) = proposal.target.call(proposal.callData);
            require(success, "Execution failed");
        }

        emit ProposalExecuted(proposalId);
    }

    // ============ LIQUIDITY MINING ============

    function setLiquidityMiningContract(address _contract) external onlyOwner {
        liquidityMiningContract = _contract;
        _mint(_contract, LIQUIDITY_MINING);
    }

    // ============ ADMIN ============

    function mintForInvestors(address investor, uint256 amount) external onlyOwner {
        require(totalSupply + amount <= MAX_SUPPLY, "Exceeds max");
        _mint(investor, amount);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        owner = newOwner;
    }
}
