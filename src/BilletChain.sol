// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

interface IEurNativeOracle {
    function getWeiPerEuro() external view returns (uint256 weiPerEuro, uint256 updatedAt);
}

contract BilletChain is ERC721, ReentrancyGuard {
    uint256 public maxTickets;
    uint256 public nextTicketId;
    uint256 public ticketPriceEuros;
    uint256 public maxRateAge;

    address public organizer;
    mapping(address => uint256) public pendingWithdrawals;

    IEurNativeOracle public oracle;
    mapping(uint256 => uint256) public initialPurchasePrice;

    struct Listing {
        address seller;
        uint256 price;
    }
    mapping(uint256 => Listing) public listings;

    event TicketBought(address indexed buyer, uint256 indexed tokenId, uint256 price);
    event TicketListed(address indexed seller, uint256 indexed tokenId, uint256 price);
    event ResaleBought(address indexed buyer, address indexed seller, uint256 indexed tokenId, uint256 price);
    event Withdrawal(address indexed account, uint256 amount);

    constructor(
        uint256 _maxTickets,
        uint256 _ticketPriceEuros,
        address _oracle,
        uint256 _maxRateAge,
        address _organizer
    ) ERC721("BilletChain", "BILLET") {
        require(_maxTickets > 0, "Max tickets is zero");
        require(_ticketPriceEuros > 0, "Ticket price is zero");
        require(_oracle != address(0), "Oracle is zero");
        require(_maxRateAge > 0, "Max rate age is zero");
        require(_organizer != address(0), "Organizer is zero");

        maxTickets = _maxTickets;
        nextTicketId = 1;
        ticketPriceEuros = _ticketPriceEuros;
        oracle = IEurNativeOracle(_oracle);
        maxRateAge = _maxRateAge;
        organizer = _organizer;
    }

    function getTicketPriceWei() public view returns (uint256) {
        (uint256 weiPerEuro, uint256 updatedAt) = oracle.getWeiPerEuro();

        require(weiPerEuro > 0, "Invalid oracle rate");
        require(updatedAt > 0, "Invalid oracle rate");
        require(updatedAt <= block.timestamp, "Invalid oracle rate");
        require(block.timestamp - updatedAt <= maxRateAge, "Stale oracle rate");

        return ticketPriceEuros * weiPerEuro;
    }

    function buyTicket() external payable nonReentrant returns (uint256) {
        require(nextTicketId <= maxTickets, "Sold out");

        uint256 price = getTicketPriceWei();

        require(msg.value == price, "Incorrect payment");
        pendingWithdrawals[organizer] += msg.value;

        uint256 tokenId = nextTicketId;
        nextTicketId++;

        initialPurchasePrice[tokenId] = price;

        _safeMint(msg.sender, tokenId);
        emit TicketBought(msg.sender, tokenId, price);

        return tokenId;
    }

    function withdraw() external nonReentrant {
        uint256 amount = pendingWithdrawals[msg.sender];

        require(amount > 0, "Nothing to withdraw");

        pendingWithdrawals[msg.sender] = 0;

        (bool success, ) = payable(msg.sender).call{value: amount}("");
        require(success, "Withdraw failed");

        emit Withdrawal(msg.sender, amount);
    }

    function listTicket(uint256 tokenId, uint256 price) external {
        require(ownerOf(tokenId) == msg.sender, "Not ticket owner");
        require(price > 0, "Price is zero");

        uint256 maxResalePrice = (initialPurchasePrice[tokenId] * 110) / 100;
        require(price <= maxResalePrice, "Resale price too high");

        require(
            getApproved(tokenId) == address(this) || isApprovedForAll(msg.sender, address(this)),
            "Contract not approved"
        );

        listings[tokenId] = Listing({
            seller: msg.sender,
            price: price
        });

        emit TicketListed(msg.sender, tokenId, price);
    }

    function buyResaleTicket(uint256 tokenId) external payable nonReentrant {
        Listing memory listing = listings[tokenId];

        require(listing.price > 0, "Ticket not for sale");
        require(ownerOf(tokenId) == listing.seller, "Seller no longer owner");

        require(
            getApproved(tokenId) == address(this) || isApprovedForAll(listing.seller, address(this)),
            "Contract not approved"
        );

        require(msg.value == listing.price, "Incorrect payment");

        delete listings[tokenId];

        pendingWithdrawals[listing.seller] += msg.value;

        _safeTransfer(listing.seller, msg.sender, tokenId);

        emit ResaleBought(msg.sender, listing.seller, tokenId, msg.value);
    }

    function countTicketsOnSale(uint256[] calldata tokenIds) external view returns (uint256 count) {
        uint256 length = tokenIds.length;

        for (uint256 i = 0; i < length; ) {
            uint256 tokenId = tokenIds[i];

            if (tokenId > 0 && tokenId < nextTicketId) {
                Listing memory listing = listings[tokenId];

                if (listing.price > 0 && ownerOf(tokenId) == listing.seller) {
                    count++;
                }
            }

            unchecked {
                i++;
            }
        }
    }
}